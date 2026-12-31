# Main scene controller.
#
# Responsibilities:
#   - Bind the SubViewport's render output to the Display TextureRect.
#   - DRIVE THE ORBIT CAMERA. The Camera3D lives inside a SubViewport that has
#     no SubViewportContainer above it, which means input events and mouse
#     position queries inside the SubViewport are unreliable. So we do all
#     mouse + keyboard handling here at the root (where input absolutely
#     works) and just update the Camera3D's transform directly.
#   - Show a small debug HUD with live input state so we can diagnose what's
#     happening when the camera doesn't respond.

extends Node

const CreatureNaming = preload("res://scripts/creature_naming.gd")
const MakeItThere = preload("res://scripts/make_it_there.gd")
const GuardianJournal = preload("res://scripts/guardian_journal.gd")
const GuardianMindOnboarding = preload("res://scripts/guardian_mind_onboarding.gd")
const MindNarrator = preload("res://scripts/mind_narrator.gd")
const MindDebug = preload("res://scripts/mind_debug.gd")
const MindScheduler = preload("res://scripts/mind_scheduler.gd")
const KeeperInput = preload("res://scripts/keeper_input.gd")
const _DartTrailPoolScript = preload("res://scripts/dart_trail_pool.gd")
const KeeperCare = preload("res://scripts/keeper_care.gd")
const MindConversation = preload("res://scripts/mind_conversation.gd")
const _TankMindScript = preload("res://scripts/tank_mind.gd")
const _TankDialogueScript = preload("res://scripts/tank_dialogue.gd")
const KeeperChat = preload("res://scripts/keeper_chat.gd")
const ChatActions = preload("res://scripts/keeper_chat_actions.gd")
const TankTopics = preload("res://scripts/tank_chat_topics.gd")
const UiPanelManagerScript = preload("res://scripts/ui_panel_manager.gd")
const _DayTimeline = preload("res://scripts/day_timeline.gd")
const OnboardingRuntimeScript = preload("res://scripts/onboarding_runtime.gd")
const _QuantizeShader = preload("res://shaders/palette_quantize.gdshader")
const _QuantizePotatoShader = preload("res://shaders/palette_quantize_potato.gdshader")
const _RenderLook := preload("res://scripts/render_look.gd")
const _PigmentFieldScript := preload("res://scripts/pigment_field.gd")
const _Moments = preload("res://scripts/tank_moments.gd")
const _FlowScreenShader := preload("res://shaders/flow_screen.gdshader")
const _FlowScreenCpu := preload("res://scripts/flow_screen_cpu.gd")
const _UiNavIcons := preload("res://scripts/ui_nav_icons.gd")
const _CaptureReadiness := preload("res://scripts/capture_readiness.gd")
const _TankConfigScript := preload("res://scripts/tank_config.gd")

const GLOBAL_PREFS_PATH := "user://global_prefs.cfg"
# VISUAL_TRUTH_500 #398 — hide the first incomplete world frame behind the curtain.
const BUILD_SETTLE_CURTAIN_TIMEOUT_S: float = 12.0
const PHOTO_EXPORT_SCALE: int = 2
const VOICE_BODY_FIRST_DELAY_S: float = 0.75
const VOICE_TEMPLATE_DELAY_S: float = 0.35



@onready var sub_viewport: SubViewport = $SubViewport
@onready var display: TextureRect = $Display
# Internal-res post chain: 3D SubViewport → palette quantize at render size →
# Display upscales the post output (cheap nearest blit, no fullscreen shader).
var _post_viewport: SubViewport = null
var _post_display: TextureRect = null
var _look_materials: Dictionary = {}
var _finish_materials: Dictionary = {}
var _uniform_name_cache: Dictionary = {}
var _look_signal_hooked: bool = false
var _look_time: float = 0.0
var _pigment_field: Node = null
var _pigment_cut_frame: int = -1
var _flow_view: SubViewport = null
var _flow_mat: ShaderMaterial = null
var _flow_cpu_img: Image = null
var _flow_cpu_tex: ImageTexture = null
var _flow_cpu_frame: int = 0
var _use_flow_cpu: bool = false
var _letterbox: ColorRect = null
var _display_glass: ShaderMaterial = null
var _display_sharp: ShaderMaterial = null
var _display_paper: ShaderMaterial = null
var _pixel_hold: float = 0.0
@onready var camera: Camera3D = $SubViewport/World/Camera3D
@onready var world: Node3D = $SubViewport/World
@onready var settings_panel: PanelContainer = $SettingsPanel
@onready var render_panel: PanelContainer = $RenderPanel
@onready var sound_panel: PanelContainer = $SoundPanel
@onready var adopt_panel: PanelContainer = $AdoptPanel
# Lazy-built; see _toggle_mind_panel (BROAD_DIRECTIONS #17).
var _mind_panel: Control = null
# Lazy-built; see _toggle_chronicle_panel (tank history as a story).
var _chronicle_panel: Control = null
# Lazy-built; see _toggle_milestones_panel (trophy room / VISUAL_TRUTH #432).
var _milestones_panel: Control = null
# Lazy-built; see _toggle_vessel_picker (tank realism pass).
var _vessel_picker: Control = null
@onready var library_panel: PanelContainer = $LibraryPanel
@onready var creature_creator_panel: PanelContainer = $CreatureCreatorPanel
@onready var walkthrough_overlay: Control = $WalkthroughOverlay
@onready var aquascape_palette: PanelContainer = $AquascapeToolPalette

# Top-bar HUD — restructured 2026 into clusters + chip strip. All buttons are
# unique_name_in_owner so the script paths survive future re-parenting.
@onready var top_hud: Control = $TopHUD
@onready var right_rail: Control = %RightRail
@onready var left_cluster: PanelContainer = %LeftCluster
@onready var right_cluster: PanelContainer = %RightCluster
@onready var stats_bar: PanelContainer = %StatsBar
@onready var settings_toggle: Button = %SettingsToggle
@onready var render_toggle: Button = %RenderToggle
@onready var sound_toggle: Button = %SoundToggle
@onready var adopt_toggle: Button = %AdoptToggle
@onready var library_toggle: Button = %LibraryToggle
@onready var creature_creator_toggle: Button = %CreatureCreatorToggle
@onready var aquascape_toggle: Button = %AquascapeToggle
@onready var notifications_toggle: Button = %NotificationsToggle
@onready var menu_button: Button = %MenuButton
@onready var portal_toggle: Button = %PortalToggle
@onready var controls_hint: Label = $FooterBar/Margin/HBox/ControlsHint
@onready var footer_bar: PanelContainer = $FooterBar
@onready var footer_hint_spacer: Control = $FooterBar/Margin/HBox/Spacer

# Focus / immersive mode — hides chrome for an unobstructed tank view.
var _immersive_mode: bool = false
var _immersive_exit_btn: Button = null
# Photo framing: the tank fills the screen. A small strip holds the clock,
# the shutter, and a way out. That strip can hide too.
var _photo_framing: bool = false
var _photo_measure: bool = false
var _photo_labels: bool = false
var _photo_grid: bool = false
var _photo_grid_mode: int = 0
var _photo_grid_rect: ColorRect = null
var _photo_fstop: float = 5.6
var _photo_focus_dist: float = -1.0
var _photo_exposure: float = 0.0
var _photo_saved_phase: float = -1.0
var _photo_saved_scale: float = -1.0
var _photo_paused: bool = false
var _photo_step_frames: int = 0
var _photo_crop_guide: String = "off"
var _photo_view_restore: Vector2i = Vector2i.ZERO
var _opening_active: bool = false
var _opening_overlay: ColorRect = null
var _opening_plate: TextureRect = null
var _opening_title: Label = null
var _opening_hint: Label = null
var _opening_settled: bool = false
var _boot_had_fish: bool = false
var _first_fish_marked: bool = false
var _opening_tween: Tween = null
var _timelapse_until: float = 0.0
const _PhotoLens = preload("res://scripts/photo_lens.gd")
const _PhotoMode = preload("res://scripts/photo_mode.gd")
const _CameraRig = preload("res://scripts/camera_rig.gd")
const ShowreelTour = preload("res://scripts/showreel_tour.gd")
var _photo_chrome_on: bool = true
var _photo_shot_restore_chrome: bool = true
var _photo_mode_saved: Array = []
var _photo_strip: PanelContainer = null
var _photo_reveal: Button = null
var _day_clock: Control = null
var _photo_clock: Control = null
var _photo_hand_check: CheckBox = null
var _photo_aperture: HSlider = null
var _photo_aperture_label: Label = null
var _photo_roll: HSlider = null
var _photo_gear_check: CheckBox = null
var _light_btn: Button = null
var _light_panel: PanelContainer = null
# Top-of-panel preset picker. "custom" means "user is on their own".
var _light_preset_option: OptionButton = null
# --- Global section (drives the postprocess tint, sun, room) ---
var _light_master_check: CheckBox = null
var _light_day_cycle_check: CheckBox = null
var _light_day_phase_slider: HSlider = null
var _light_day_phase_value: Label = null
var _light_day_phase_dragging: bool = false
var _light_day_length_slider: HSlider = null
var _light_day_length_value: Label = null
var _light_sunset_drama_slider: HSlider = null
var _light_sunset_drama_value: Label = null
var _light_global_intensity_slider: HSlider = null
var _light_global_intensity_value: Label = null
var _light_global_warmth_slider: HSlider = null
var _light_global_warmth_value: Label = null
# --- Tank fixture section (artificial light only) ---
var _light_tank_check: CheckBox = null
var _light_fixture_cycle_check: CheckBox = null
var _light_fixture_status: Label = null
var _light_heater_check: CheckBox = null
var _light_caustics_check: CheckBox = null
var _light_fixture_intensity_slider: HSlider = null
var _light_fixture_intensity_value: Label = null
var _light_fixture_color_picker: ColorPickerButton = null
var _light_beams_check: CheckBox = null
var _light_beam_strength_slider: HSlider = null
var _light_beam_strength_value: Label = null
var _light_room_darkness_slider: HSlider = null
var _light_room_darkness_value: Label = null
var _light_tank_glow_slider: HSlider = null
var _light_tank_glow_value: Label = null
# --- Accent & moonlight section ---
var _light_backlight_check: CheckBox = null
var _light_backlight_intensity_slider: HSlider = null
var _light_backlight_intensity_value: Label = null
var _light_backlight_color_picker: ColorPickerButton = null
var _light_moon_check: CheckBox = null
var _light_moon_intensity_slider: HSlider = null
var _light_moon_intensity_value: Label = null
var _light_moon_color_picker: ColorPickerButton = null
var _light_accent1_check: CheckBox = null
var _light_accent1_intensity_slider: HSlider = null
var _light_accent1_intensity_value: Label = null
var _light_accent1_color_picker: ColorPickerButton = null
var _light_accent2_check: CheckBox = null
var _light_accent2_intensity_slider: HSlider = null
var _light_accent2_intensity_value: Label = null
var _light_accent2_color_picker: ColorPickerButton = null
# --- Post-process section (surfaces palette_quantize uniforms) ---
var _light_pp_vignette_slider: HSlider = null
var _light_pp_vignette_value: Label = null
var _light_pp_vignette_falloff_slider: HSlider = null
var _light_pp_vignette_falloff_value: Label = null
var _light_pp_bloom_threshold_slider: HSlider = null
var _light_pp_bloom_threshold_value: Label = null
var _light_pp_bloom_strength_slider: HSlider = null
var _light_pp_bloom_strength_value: Label = null
var _light_selective_glow_slider: HSlider = null
var _light_selective_glow_value: Label = null
var _light_pp_outline_slider: HSlider = null
var _light_pp_outline_value: Label = null
var _light_pp_dither_slider: HSlider = null
var _light_pp_dither_value: Label = null
var _light_pp_crt_slider: HSlider = null
var _light_pp_crt_value: Label = null
var _light_pp_region_dither_check: CheckBox = null
var _light_pp_bank_lock_check: CheckBox = null
# --- Ambient / biolum / caustic strength (the "v2 quick wins") ---
var _light_ambient_floor_slider: HSlider = null
var _light_ambient_floor_value: Label = null
var _light_biolum_slider: HSlider = null
var _light_clarity_slider: HSlider = null
var _light_clarity_value: Label = null
var _light_wave_slider: HSlider = null
var _light_wave_value: Label = null
var _light_sparkle_slider: HSlider = null
var _light_sparkle_value: Label = null
var _light_biolum_value: Label = null
var _light_caustic_strength_slider: HSlider = null
var _light_caustic_strength_value: Label = null
# --- Per-phase color override (#14) ---
var _light_tod_override_check: CheckBox = null
var _light_tod_dawn_picker: ColorPickerButton = null
var _light_tod_day_picker: ColorPickerButton = null
var _light_tod_dusk_picker: ColorPickerButton = null
var _light_tod_night_picker: ColorPickerButton = null
# --- Sun direction 2D pad (#5) ---
var _light_sun_pad: Control = null
# Set to true while a preset is being applied programmatically so the
# slider-change handlers don't snap the preset back to "custom".
var _light_applying_preset: bool = false
var _light_player_until: int = 0
var _light_hold_down: bool = false
var _light_before: Dictionary = {}
var _light_hold_live: Dictionary = {}
var _light_baseline_ms: int = 0
var _light_plant_hint: Label = null

# Stat chip refs — built once in _ready, value labels updated on stats_changed.
# Keys: "state", "fauna", "flora", "water", "alert".
var _chips: Dictionary = {}
# Layout breakpoint — last computed, drives _apply_hud_layout decisions.
var _hud_layout: String = ""
var _rail_dock: String = ""
var _rail_vbox: VBoxContainer = null
var _rail_hbox: HBoxContainer = null
var _rail_spacer: Control = null
var _last_rail_sync_hash: int = -1
# Tracks last mobile orientation used for internal render sizing.
# -1 = unset, 0 = landscape, 1 = portrait.
var _mobile_render_orientation: int = -1
# Idle-dim state for the top HUD (mirrors MobileHUD's behavior).
var _hud_idle_seconds: float = 0.0
const HUD_IDLE_DIM_SECONDS: float = 5.0
const HUD_DIM_MODULATE: Color = Color(1, 1, 1, 0.35)
const SCREENSAVER_DIM_MODULATE: Color = Color(1, 1, 1, 0.08)
const NIGHT_WATCHSCREENSAVER_S: float = 120.0
var _moonlight_suggested: bool = false
const HUD_LIT_MODULATE: Color = Color(1, 1, 1, 1)
# VISUAL_TRUTH_500 #407 — long idle hides chrome for a clean frame.
const IDLE_REVEAL_TIMEOUT_S: float = 60.0
const IDLE_REVEAL_BLEND_S: float = 4.0
const IDLE_REVEAL_MODULATE: Color = Color(1, 1, 1, 0.03)
# VISUAL_TRUTH_500 #395 — focus/fullscreen chrome crossfade duration.
const IMMERSIVE_CROSSFADE_S: float = 0.2

@onready var portal_container: Control = $PortalContainer
@onready var portal_display: TextureRect = $PortalContainer/PortalDisplay
@onready var portal_hint: Label = $PortalContainer/PortalHint

# Follow system. ONE creature is followed at a time; _follow_mode decides how
# it's presented. PIP = circular magnifier overlay (the main camera stays free);
# CINEMATIC = the main camera glides to track it. This replaces the old split
# between _portal_open/_portal_target (PiP) and a separate _follow_target.
enum FollowMode { OFF, PIP, CINEMATIC }
var _follow_mode: int = FollowMode.OFF
# Scope that next/prev (← / →, portal arrows, panel) walks through.
enum CycleScope { ALL, FAVORITES, SPECIES }
var _cycle_scope: int = CycleScope.ALL
# Emitted whenever the followed creature changes (null when follow stops) so the
# Residents panel can sync its "now following" header and row highlight.
signal follow_target_changed(creature: Node)
var _portal_mat: ShaderMaterial = null
const PORTAL_ZOOM: float = 3.5
# Live magnifier zoom (scroll over the porthole to adjust); defaults to PORTAL_ZOOM.
var _portal_zoom: float = PORTAL_ZOOM
const PORTAL_ZOOM_MIN: float = 1.5
const PORTAL_ZOOM_MAX: float = 7.0

# PiP info panel elements
var _portal_info_panel: MarginContainer = null
var _portal_name_lbl: Label = null
var _portal_lineage_lbl: Label = null
var _portal_relation_lbl: Label = null
var _portal_stats_lbl: Label = null
# Portal overlay controls (cycle / favorite / cinematic-toggle).
var _portal_prev_btn: Button = null
var _portal_next_btn: Button = null
var _portal_fav_btn: Button = null
var _portal_mode_btn: Button = null
var _portal_layout_btn: Button = null
# Glass-card redesign: one frosted-glass card holds the porthole + info, with two
# switchable arrangements (porthole above vs beside the info).
enum PortalLayout { ABOVE, BESIDE }
var _portal_layout: int = PortalLayout.ABOVE
var _portal_glass_bg: ColorRect = null
var _portal_glass_mat: ShaderMaterial = null
var _portal_info_vbox: VBoxContainer = null
var _portal_ctrls: HBoxContainer = null
var _portal_scaffold: Control = null
# Rename dialog (click the portal name to rename the followed creature).
var _rename_dialog: AcceptDialog = null
var _rename_edit: LineEdit = null
var _rename_target: Node = null
# In-tank favorite halos: instance_id -> Label3D star parented to the creature.
var _fav_halos: Dictionary = {}
# In-tank thought marker on the followed fish (symbol only — text is screen UI).
var _follow_thought_symbol: Label3D = null
var _follow_thought_strip: PanelContainer = null
var _follow_thought_strip_name: Label = null
var _follow_name_rule: ColorRect = null
var _follow_thought_strip_body: Label = null
var _follow_thought_tw_full: String = ""
var _follow_thought_tw_idx: int = 0
var _follow_thought_tw_gen: int = 0
var _keeper_say_edit: LineEdit = null
var _keeper_ack_label: Label = null
var _keeper_ack_t: float = 0.0
# Short visible conversation log under the strip (keeper line + replies).
var _keeper_history_label: Label = null
var _keeper_history: Array = []
const KEEPER_HISTORY_MAX: int = 8
const KEEPER_HISTORY_SHOWN: int = 4
var _chat: KeeperChat
var _chat_scroll: ScrollContainer
var _chat_actions: HBoxContainer
var _chat_compose: HBoxContainer
var _chat_send: Button
var _chat_switch: Button
var _chat_topics: MenuButton
var _chat_tank_name := ""
var _chat_drafts := {}
var _tank_draft_explicit := false
var _chat_recipient := 0
var _chat_until_ms := 0
var _chat_prompt := ""
var _chat_last_line := ""
# Tank speaks first (TankDialogue rate-limits; this only throttles the poll).
const TANK_INITIATIVE_POLL_S: float = 2.0
var _tank_initiative_rt: Dictionary = {}
var _tank_initiative_cd: float = 4.0
# Overheard fish-to-fish chatter while the keeper is silent (TankDialogue
# owns the rate limits; this only throttles the poll and staggers lines).
const CHATTER_POLL_S: float = 6.0
const CHATTER_LINE_STEP_S: float = 2.6
const KEEPER_PRESENT_IDLE_S: float = 600.0
var _chatter_rt: Dictionary = {}
var _chatter_cd: float = 20.0
var _chatter_gen: int = 0
# Fish ask the keeper (TankQuestions owns rate limits / persistence; this only
# throttles the poll). The keeper counts as present after recent input.
const KEEPER_QUESTION_POLL_S: float = 5.0
const KEEPER_QUESTION_PRESENT_S: float = 120.0
var _keeper_question_rt: Dictionary = {}
var _keeper_question_cd: float = 12.0
var _keeper_last_spoke_ms: int = 0
var _keeper_cam_prev: Vector3 = Vector3.ZERO
var _keeper_cursor_prev: Vector2 = Vector2.ZERO
const FOLLOW_THOUGHT_CHAR_S: float = 0.034
const FOLLOW_INNER_THOUGHT_INTERVAL_S: float = 48.0
var _follow_inner_thought_cd: float = 0.0
var _follow_inner_thought_last_line: String = ""
var _workspace_inspector: Label = null
var _workspace_inspector_accum: float = 0.0
var _perf_hud: Label = null
var _palette_count_accum: float = 0.0
var _palette_count_cached: int = -1
# In-place body label for streaming away-recap toasts (avoids notification spam).
var _guardian_recap_toast_body: Label = null
var _guardian_recap_toast: Toast = null
var _last_guardian_line_shown: String = ""
var _photo_letterbox_top: ColorRect = null
var _photo_letterbox_bottom: ColorRect = null
var _photo_letterbox_left: ColorRect = null
var _photo_letterbox_right: ColorRect = null
var _photo_flash: ColorRect = null
var _palette_debug_label: Label = null
# Selection reticle ring on the currently-followed creature (distinct from the
# favorite halos). Lives under `world`, repositioned each frame.
var _follow_reticle: MeshInstance3D = null
var _attention_halo: MeshInstance3D = null
var _reticle_phase: float = 0.0
# Cinematic framing + auto-tour "cinema mode".
var _follow_lock: bool = false            # true = rigidly centered; false = deadzone roam
var _cinema_active: bool = false
var _cinema_shot: int = 0
var _cinema_shot_t: float = 0.0
var _cinema_letter_t: float = 0.0
const _CinemaTour = preload("res://scripts/cinema_tour.gd")
var _cinema_accum: float = 0.0
var _cinema_auto: bool = false            # true when the idle screensaver started the tour
const FOLLOW_LEAD_TIME: float = 0.4       # seconds of velocity lookahead
const FOLLOW_LERP_K: float = 3.0
const FOLLOW_DEADZONE: float = 0.9        # world units the subject may roam before the cam chases
const FOLLOW_OCCLUDE_HOLD_S: float = 1.8  # HOLISTIC #025 sustained hide before nudge
const FOLLOW_OCCLUDE_MAX: float = 0.38    # world-unit cap on orbit-target bias
var _follow_chasing: bool = false         # HOLISTIC #027 hysteresis across the deadzone
var _follow_los_blocked_s: float = 0.0
var _follow_los_nudge: Vector3 = Vector3.ZERO
var _follow_hold_aim: Vector3 = Vector3.ZERO
var _follow_hold_valid: bool = false
var _follow_reticle_age: float = 0.0
var _follow_handoff_s: float = 0.0
var _follow_slide_sign: float = 1.0
# Orbit radius to restore when a CINEMATIC follow ends. 0 = nothing saved.
var _follow_saved_radius: float = 0.0
const CINEMA_INTERVAL_S: float = 12.0
const SCREENSAVER_IDLE_S: float = 45.0    # idle time before an auto favorites-tour kicks in
# Multi-tank template showreel (store video + shelf "Showreel" button).
var _showreel_presenting: bool = false
var _showreel_dwell_t: float = 0.0
var _showreel_advancing: bool = false
var _showreel_layer: Control = null
var _showreel_title: Label = null
var _showreel_tagline: Label = null
var _showreel_progress: Label = null
var _showreel_hint: Label = null
var _showreel_chrome_t: float = 0.0
var _showreel_fade: ColorRect = null

# Cached SimDriver ref for time_scale + seed + day_phase queries.
var _sim: Node = null
# Last-known ecosystem stats (updated via SimDriver.stats_changed signal).
var _stats: Dictionary = {}
# Edge-detect for key triggers.
var _key_was_pressed: Dictionary = {}

# Orbit state - default angle is the "feels nice" view the user landed on
# (drag to refine, F to reset back to this).
# Hero rest pose — tank as subject without crowding the frame.
# Optical centre / rule-of-thirds Y; slight above-looking pitch; FOV ~45°.
const TankSizing := preload("res://scripts/tank_sizing.gd")
const DEFAULT_TARGET := Vector3(0, 2.8, 0)
const DEFAULT_RADIUS := 15.5
const DEFAULT_YAW := -0.175
const DEFAULT_PITCH := 0.14
const DEFAULT_FOV := 45.0
# Rule-of-thirds bias — substrate ~lower third, waterline ~upper third (#6).
const HERO_TARGET_Y_FRAC := 0.48
# Soft framing — allow close zooms; only stop short of clipping the glass.
const HERO_MAX_FILL := 0.95
const HERO_TARGET_FILL := 0.58
# Portrait-cylinder camera defaults. A tall round tank seen from a portrait
# phone reads best with the camera level (low pitch), pulled back further
# (cylinder is taller than the standard box), and looking at mid-height.
# Computed dynamically in _default_camera_for_tank() so it tracks the
# tank's actual height instead of hard-coding.
const PORTRAIT_DEFAULT_PITCH := 0.14
const PORTRAIT_DEFAULT_YAW := -0.28

var target: Vector3 = DEFAULT_TARGET
var radius: float = DEFAULT_RADIUS
var yaw: float = DEFAULT_YAW
var pitch: float = DEFAULT_PITCH
# HOLISTIC #022 — player framing stashed while a side panel steals centre space.
# Closing the panel restores this rather than resetting to the hero default.
var _panel_framing_stash: Dictionary = {}
var _panel_framing_active: bool = false
# Set when the player orbits/pans while a panel is open — stop re-biasing.
var _panel_framing_suppressed: bool = false
# HOLISTIC #035 — stable vessel input scale (fit radius × footprint), not live zoom.
var _vessel_speed_scale: float = 1.0
# HOLISTIC #027 — previous eye position for pixel-snap settle speed.
var _cam_eye_prev: Vector3 = Vector3.INF
var _cam_eye_speed: float = 0.0


# Pick camera defaults that frame the current tank well. Tall cylinders in
# a portrait viewport get pulled back further and looked at level (low
# pitch) so the user sees the full water column top-to-bottom. Wide boxes
# in landscape keep the classic 3/4 perspective. Returns {target, radius,
# yaw, pitch} so callers can apply uniformly.
func _default_camera_for_tank() -> Dictionary:
	var cfg := _cfg()
	var shape: String = String(cfg.get("tank_shape")) if cfg != null else "box"
	var tank_h: float = float(cfg.get("tank_height")) if cfg != null else 7.0
	var tank_hw: float = float(cfg.get("tank_half_w")) if cfg != null else 8.0
	var tank_hd: float = float(cfg.get("tank_half_d")) if cfg != null else 4.0
	var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1536, 864)
	var portrait: bool = vp.y > vp.x * 1.02
	# Tall round tank seen on a tall screen: portrait camera.
	var fov: float = float(camera.fov) if camera != null else 55.0
	if cfg != null and float(cfg.get("camera_fov")) > 1.0:
		fov = float(cfg.get("camera_fov"))
	var aspect: float = vp.x / maxf(1.0, vp.y)
	var regions: Dictionary = _ui_regions()
	if not regions.is_empty():
		aspect = HudLayout.available_aspect(regions, aspect)
	# Scenario-authored orbit (HOLISTIC #021). TankConfig carries per-scenario
	# yaw/pitch/target; hero_fit_radius sizes the shell with a capped stand
	# contribution so furniture does not dominate short tanks (#023).
	var hero_y: float = tank_h * HERO_TARGET_Y_FRAC
	var orbit: Dictionary = CameraController.scenario_hero_orbit(
		cfg, DEFAULT_YAW, DEFAULT_PITCH, hero_y)
	var yaw_v: float = float(orbit["yaw"])
	var pitch_v: float = float(orbit["pitch"])
	var target_v: Vector3 = orbit["target"] as Vector3
	# VISUAL_TRUTH_500 #386 — scenario picker hero_cam table (012).
	var scenario_id := String(cfg.scenario_template_id) if cfg != null else ""
	var hero_tbl: Dictionary = {}
	var authored_radius: float = 0.0
	if not scenario_id.is_empty():
		hero_tbl = ScenarioPicker.hero_cam_for(scenario_id)
		if not hero_tbl.is_empty():
			yaw_v = float(hero_tbl.get("yaw", yaw_v))
			pitch_v = float(hero_tbl.get("pitch", pitch_v))
			target_v.y = float(hero_tbl.get("height", target_v.y))
			authored_radius = float(hero_tbl.get("radius", 0.0))
	if shape == "cylinder" and portrait and hero_tbl.is_empty():
		var radius_px: float = CameraController.hero_fit_radius(tank_hw, tank_hd, tank_h, fov,
			aspect, PORTRAIT_DEFAULT_YAW, PORTRAIT_DEFAULT_PITCH, 0.78)
		_refresh_vessel_speed_scale(radius_px, maxf(tank_hw, tank_hd))
		return {
			"target": Vector3(0.0, tank_h * HERO_TARGET_Y_FRAC, 0.0),
			"radius": clampf(radius_px, MIN_RADIUS, MAX_RADIUS),
			"yaw": PORTRAIT_DEFAULT_YAW,
			"pitch": PORTRAIT_DEFAULT_PITCH,
		}
	if shape == "cylinder" and portrait and not hero_tbl.is_empty():
		var cyl_r: float = authored_radius if authored_radius > 0.0 else \
			CameraController.hero_fit_radius(tank_hw, tank_hd, tank_h, fov, aspect, yaw_v, pitch_v, 0.78)
		_refresh_vessel_speed_scale(cyl_r, maxf(tank_hw, tank_hd))
		return {
			"target": Vector3(0.0, target_v.y, 0.0),
			"radius": clampf(cyl_r, MIN_RADIUS, MAX_RADIUS),
			"yaw": yaw_v,
			"pitch": pitch_v,
		}
	# Hero 3/4 — optical centre, scenario pitch/yaw. Radius fits tank + capped
	# stand to ~68% of the usable view at the live fov and aspect.
	var hero_r: float = authored_radius if authored_radius > 0.0 else \
		CameraController.hero_fit_radius(tank_hw, tank_hd, tank_h, fov, aspect, yaw_v, pitch_v, 0.75)
	var section_pan: bool = tank_hw > tank_hd * 2.2 and not portrait
	if section_pan and authored_radius <= 0.0:
		hero_r *= 0.72
	if aspect > 2.15:
		if authored_radius <= 0.0:
			hero_r *= 1.12
		target_v.x = 0.0
	_refresh_vessel_speed_scale(hero_r, maxf(tank_hw, tank_hd))
	return {
		"target": target_v,
		"radius": clampf(hero_r, MIN_RADIUS, MAX_RADIUS),
		"yaw": yaw_v,
		"pitch": pitch_v,
		"section_pan": section_pan,
	}


func _refresh_vessel_speed_scale(fit_r: float, footprint_r: float) -> void:
	_vessel_speed_scale = CameraController.vessel_speed_scale(fit_r, footprint_r)


func _orbit_sens() -> float:
	return CameraController.orbit_sensitivity(_vessel_speed_scale)


func _pan_sens() -> float:
	return CameraController.pan_sensitivity(_vessel_speed_scale)


func _dolly_sens() -> float:
	return CameraController.dolly_sensitivity(_vessel_speed_scale)


# Soft clamp — keep a tiny margin so extreme zoom-in doesn't clip glass,
# but leave a wide orbit shell for intentional close-ups and pull-backs.
func _clamp_radius_to_frame(r: float) -> float:
	var cfg := _cfg()
	var tank_hw: float = float(cfg.get("tank_half_w")) if cfg != null else 8.0
	var tank_hd: float = float(cfg.get("tank_half_d")) if cfg != null else 4.0
	var span: float = maxf(tank_hw, tank_hd * 0.85)
	# Absolute floor for close-ups (~3.5 on a standard box); no hero-fill lock.
	var min_r: float = clampf(span * 0.35, MIN_RADIUS, DEFAULT_RADIUS * 0.55)
	return clampf(r, min_r, MAX_RADIUS)


# Apply the shape-aware defaults to the camera state. Used by F-key reset,
# double-tap reset, and the new "Reset view" button in the Camera Views
# panel. Calls _apply_camera() at the end so the change is immediate.
func _reset_camera_to_default() -> void:
	# Follow locks the orbit every frame, so a reset that leaves it on
	# snaps straight back and looks like F did nothing.
	clear_follow()
	var d: Dictionary = _default_camera_for_tank()
	_abandon_panel_framing()
	_auto_orbit = false
	_cam_zoom_vel = 0.0
	_zoom_budget = 0.0
	var reduced: bool = AccessibilityRuntime.reduced_motion_enabled()
	_glide_camera_to(d, CameraController.motion_seconds(0.8, reduced))


# VISUAL_TRUTH_500 #406 — Home eases to scenario hero framing.
func _ease_camera_home() -> void:
	clear_follow()
	var d: Dictionary = _default_camera_for_tank()
	_abandon_panel_framing()
	_auto_orbit = false
	_cam_zoom_vel = 0.0
	_zoom_budget = 0.0
	var reduced: bool = AccessibilityRuntime.reduced_motion_enabled()
	_glide_camera_to(d, CameraController.motion_seconds(0.6, reduced))


# Manual orbit/pan while a side panel is stealing centre: drop the stash so
# closing the panel keeps the player's edit instead of replaying the pre-open
# shot (HOLISTIC #022).
var _panel_frame_tween: Tween = null


func _glide_camera_to(d: Dictionary, dur: float) -> void:
	if _panel_frame_tween != null and _panel_frame_tween.is_valid():
		_panel_frame_tween.kill()
	var start_target: Vector3 = target
	var start_yaw: float = yaw
	var start_pitch: float = pitch
	var start_radius: float = radius
	var goal_target: Vector3 = d["target"]
	var goal_yaw: float = float(d["yaw"])
	var goal_pitch: float = float(d["pitch"])
	var goal_radius: float = float(d["radius"])
	_panel_frame_tween = create_tween()
	_panel_frame_tween.tween_method(func(w: float) -> void:
		target = start_target.lerp(goal_target, w)
		yaw = lerp_angle(start_yaw, goal_yaw, w)
		pitch = lerpf(start_pitch, goal_pitch, w)
		radius = lerpf(start_radius, goal_radius, w)
		_apply_camera()
	, 0.0, 1.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _ease_camera_size(goal: float) -> void:
	if camera == null:
		return
	var start: float = camera.size
	var dur: float = CameraController.motion_seconds(0.35, AccessibilityRuntime.reduced_motion_enabled())
	var tw := create_tween()
	tw.tween_method(func(s: float) -> void:
		if camera != null:
			camera.size = s
	, start, goal, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _ease_camera_target(goal: Vector3) -> void:
	if _panel_frame_tween != null and _panel_frame_tween.is_valid():
		_panel_frame_tween.kill()
	var start: Vector3 = target
	_panel_frame_tween = create_tween()
	_panel_frame_tween.tween_method(func(w: float) -> void:
		target = start.lerp(goal, w)
		_apply_camera()
	, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _abandon_panel_framing() -> void:
	if _panel_frame_tween != null and _panel_frame_tween.is_valid():
		_panel_frame_tween.kill()
		_panel_frame_tween = null
	if _panel_framing_active:
		_panel_framing_suppressed = true
	_panel_framing_stash.clear()
	_panel_framing_active = false


func _zoom_camera_by_factor(factor: float, coast: bool = false) -> void:
	if camera == null:
		return
	# Cinematic follow rewrites radius every frame. A pinch has to take
	# the camera back or the zoom is undone before the next draw.
	_release_cinematic_follow()
	if _current_projection_id == "perspective":
		var prev_r: float = radius
		radius = CameraController.zoom_radius(radius, factor)
		# Trackpad / pinch stream continuous events — coasting fights them.
		if coast:
			_cam_zoom_vel = (radius - prev_r) * 6.0
		else:
			_cam_zoom_vel = 0.0
	else:
		camera.size = CameraController.zoom_ortho(camera.size, factor)
		_cam_zoom_vel = 0.0
	_apply_camera()


func _zoom_from_scroll_event(mb: InputEventMouseButton) -> void:
	var wheel_up: bool = mb.button_index == MOUSE_BUTTON_WHEEL_UP
	if _aquascape_scroll_build_plane(wheel_up):
		return
	if _mouse_over_porthole():
		_adjust_portal_zoom(1.1 if wheel_up else (1.0 / 1.1))
		return
	# Wheel-up = zoom in = smaller radius = negative log zoom.
	var lz: float = CameraController.scroll_log_zoom(mb.factor)
	_queue_zoom(-lz if wheel_up else lz, mb.position)


# Two-finger trackpad scroll. `delta` is in scroll units, positive-down for y
# and positive-right for x on macOS.
func _handle_pan_gesture(pg: InputEventPanGesture) -> void:
	var d: Vector2 = CameraController.pan_gesture_axes(pg.delta)
	if d.length_squared() < 0.000001:
		return
	if _mouse_over_porthole():
		if absf(d.y) > 0.01:
			_adjust_portal_zoom(1.0 - clampf(d.y, -0.4, 0.4) * 0.12)
		return
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE):
		# Shift/Space + two fingers slides the tank, matching Shift/Space + drag.
		_pan_camera_by_pixels(d * TRACKPAD_PAN_PIXELS)
		return
	# Vertical → zoom. Fingers up (delta.y negative on macOS) pushes in, the
	# same direction as a wheel-up notch.
	if absf(d.y) > 0.001:
		_queue_zoom(d.y * TRACKPAD_PAN_ZOOM, pg.position)
	# Horizontal → orbit yaw. Free on a trackpad and it is the one camera axis
	# you cannot otherwise reach without pressing a button.
	if absf(d.x) > 0.001:
		yaw += d.x * TRACKPAD_PAN_YAW
		_cam_spin_yaw = 0.0
		_abandon_panel_framing()
		_apply_camera()


# Scroll units → log zoom. Tuned so one comfortable two-finger swipe is roughly
# a 2x change, which is about what the same gesture does in a map app.
const TRACKPAD_PAN_ZOOM: float = 0.085
# Scroll units → radians of yaw.
const TRACKPAD_PAN_YAW: float = 0.028
# Scroll units → the pixel delta the existing pan path expects.
const TRACKPAD_PAN_PIXELS: float = 9.0


# Shared by Shift + two-finger scroll and the Shift-drag path, so both move the
# tank by the same amount for the same visual distance.
func _pan_camera_by_pixels(delta_px: Vector2) -> void:
	if camera == null:
		return
	var basis_c: Basis = camera.global_transform.basis
	target = CameraController.pan_target(target, delta_px,
		basis_c.x, basis_c.y, radius)
	_apply_camera()


# Add to the pending zoom budget. `anchor_px` is where the gesture happened;
# _drain_zoom() keeps the world point under it roughly fixed on screen.
func _queue_zoom(log_zoom: float, anchor_px: Vector2 = Vector2.INF) -> void:
	_zoom_budget = CameraController.clamp_zoom_budget(_zoom_budget + log_zoom)
	if anchor_px != Vector2.INF:
		_zoom_anchor_px = anchor_px
	# A fresh zoom request cancels the orbit-release coast so the two do not
	# fight over `radius`.
	_cam_zoom_vel = 0.0


# Called once per frame from _process. Applies a slice of the queued zoom.
func _drain_zoom(dt: float) -> void:
	if absf(_zoom_budget) < 0.0001:
		return
	var out: Array = CameraController.drain_zoom_budget(_zoom_budget, dt)
	var applied: float = float(out[0])
	_zoom_budget = float(out[1])
	if absf(_zoom_budget) < 0.0005:
		_zoom_budget = 0.0
	if absf(applied) < 0.000001:
		return
	# Soft bump at orbit/ortho limits so wheel/trackpad don't feel bricked.
	if _current_projection_id == "perspective":
		applied = CameraController.soften_log_zoom_at_limit(radius, applied)
	elif camera != null:
		applied = CameraController.soften_log_zoom_at_limit(
				camera.size, applied,
				CameraController.ORTHO_MIN_SIZE, CameraController.ORTHO_MAX_SIZE)
	if absf(applied) < 0.000001:
		_zoom_budget = 0.0
		return
	var before: Vector3 = _zoom_anchor_world()
	_zoom_camera_by_factor(exp(applied), false)
	# Cursor-anchored zoom: nudge the orbit target so the point that was under
	# the pointer stays put. Partial (not 1.0) so the camera still drifts back
	# toward the tank centre rather than letting you crawl away on the anchor.
	if before != Vector3.INF and _current_projection_id == "perspective":
		var after: Vector3 = _zoom_anchor_world()
		if after != Vector3.INF:
			target = CameraController.clamp_target(target + (before - after) * 0.85)
			_apply_camera()


# World point on the tank-centre plane under the zoom anchor pixel.
func _zoom_anchor_world() -> Vector3:
	if camera == null or _zoom_anchor_px == Vector2.INF:
		return Vector3.INF
	if display == null or not display.visible:
		return Vector3.INF
	# The 3D view is rendered into a SubViewport and blitted through `display`,
	# so a window pixel has to be mapped into that rect before it means
	# anything to the camera.
	var rect: Rect2 = display.get_global_rect()
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return Vector3.INF
	if not rect.has_point(_zoom_anchor_px):
		return Vector3.INF
	var vp_size: Vector2 = Vector2(camera.get_viewport().get_visible_rect().size)
	var local: Vector2 = (_zoom_anchor_px - rect.position) / rect.size * vp_size
	var origin: Vector3 = camera.project_ray_origin(local)
	var dir: Vector3 = camera.project_ray_normal(local)
	# Intersect the plane through the orbit target facing the camera.
	var n: Vector3 = (camera.global_position - target).normalized()
	var denom: float = dir.dot(n)
	if absf(denom) < 0.0001:
		return Vector3.INF
	var t: float = (target - origin).dot(n) / denom
	if t <= 0.0 or t > 500.0:
		return Vector3.INF
	return origin + dir * t


func _save_aquascape_camera() -> void:
	_aquascape_saved_camera = {
		"target": target,
		"radius": radius,
		"yaw": yaw,
		"pitch": pitch,
		"projection": _current_projection_id,
		"fov": float(camera.fov) if camera != null else 55.0,
		"ortho_size": float(camera.size) if camera != null else 18.0,
	}


func _restore_aquascape_camera() -> void:
	if _aquascape_saved_camera.is_empty():
		_reset_camera_to_default()
		apply_camera_projection("perspective")
		return
	var saved := _aquascape_saved_camera
	target = saved["target"]
	radius = clampf(float(saved["radius"]), MIN_RADIUS, MAX_RADIUS)
	yaw = float(saved["yaw"])
	pitch = clampf(float(saved["pitch"]), MIN_PITCH, MAX_PITCH)
	_release_cinematic_follow()
	_auto_orbit = false
	var proj: String = String(saved.get("projection", "perspective"))
	_current_projection_id = proj
	if camera != null:
		match proj:
			"perspective":
				camera.projection = Camera3D.PROJECTION_PERSPECTIVE
				camera.fov = float(saved.get("fov", 55.0))
			"top_down_ortho", "orthographic", "isometric", "dimetric", "ortho_elevation":
				camera.projection = Camera3D.PROJECTION_ORTHOGONAL
				camera.size = float(saved.get("ortho_size", 18.0))
			_:
				apply_camera_projection(proj)
				_aquascape_saved_camera.clear()
				return
	_apply_camera()
	_aquascape_saved_camera.clear()


func _aquascape_scroll_build_plane(wheel_up: bool) -> bool:
	if not _aquascape.is_active or not Input.is_key_pressed(KEY_SHIFT):
		return false
	if _aquascape.tool not in _AQUASCAPE_BUILD_PLANE_TOOLS:
		return false
	var delta := TerrainVoxelGrid.CELL_SIZE if wheel_up else -TerrainVoxelGrid.CELL_SIZE
	_aquascape.adjust_build_plane(delta)
	return true


# ---- Camera Views panel API ----
# Called by the Camera Views panel's preset buttons. Each preset frames the
# tank from a distinctive angle. Cylinder tanks scale the radius up to keep
# the full vertical column in frame. Box tanks use their half-width.
func apply_camera_preset(preset_id: String) -> void:
	_reset_pigment_on_cut()
	var cfg := _cfg()
	var tank_h: float = float(cfg.get("tank_height")) if cfg != null else 7.0
	var tank_hw: float = float(cfg.get("tank_half_w")) if cfg != null else 8.0
	var tank_hd: float = float(cfg.get("tank_half_d")) if cfg != null else 4.0
	var fp := _tank_footprint_from_config(cfg)
	var footprint_r: float = fp.effective_radius(0.35) if fp != null else maxf(tank_hw, tank_hd)
	var base_r: float = maxf(tank_h * 1.5, footprint_r * 2.4)
	var shape: String = String(fp.shape) if fp != null else "box"
	match shape:
		"sphere", "cylinder":
			base_r *= 1.1
		"triangle", "hex":
			base_r *= 0.94
	_release_cinematic_follow()
	_auto_orbit = false
	var goal_target := Vector3(0.0, tank_h * 0.42, 0.0)
	var goal_yaw: float = 0.0
	var goal_pitch: float = 0.0
	var goal_radius: float = base_r
	match preset_id:
		"front":
			pass
		"side":
			goal_yaw = -PI * 0.5
		"top":
			var top_frame: Dictionary = _topdown_framing()
			goal_target = top_frame["target"]
			goal_pitch = 1.40
			goal_radius = float(top_frame["radius"])
		"three_quarter":
			goal_target = Vector3(0.0, tank_h * 0.40, 0.0)
			goal_yaw = DEFAULT_YAW
			goal_pitch = DEFAULT_PITCH
			goal_radius = DEFAULT_RADIUS * (maxf(tank_hw, tank_hd * 0.85) / 8.0)
		"low":
			goal_target = Vector3(0.0, tank_h * 0.62, 0.0)
			goal_pitch = -0.72
			goal_radius = maxf(tank_h * 0.9, footprint_r * 0.85)
		"corner":
			goal_target = Vector3(tank_hw * 0.18, tank_h * 0.4, -tank_hd * 0.12)
			goal_yaw = -PI * 0.25
			goal_pitch = 0.22
			goal_radius = base_r * 0.82
		"macro":
			if _current_projection_id != "perspective":
				apply_camera_projection("perspective")
			goal_target = _macro_subject_point(tank_h)
			goal_yaw = yaw
			goal_pitch = 0.08
			goal_radius = CameraController.MACRO_MIN_RADIUS
			set_camera_fov(30.0)
		"room":
			goal_target = Vector3(0.0, tank_h * 0.32, 0.0)
			goal_yaw = DEFAULT_YAW
			goal_pitch = 0.32
			goal_radius = base_r * 1.9
		_:
			_reset_camera_to_default()
			return
	goal_radius = _clamp_radius_to_frame(goal_radius)
	goal_pitch = clampf(goal_pitch, MIN_PITCH, MAX_PITCH)
	var reduced: bool = AccessibilityRuntime.reduced_motion_enabled()
	_glide_camera_to({
		"target": goal_target,
		"yaw": goal_yaw,
		"pitch": goal_pitch,
		"radius": goal_radius,
	}, CameraController.motion_seconds(0.7, reduced))
	_haptic(10)


func _macro_subject_point(tank_h: float) -> Vector3:
	var fallback := Vector3(0.0, tank_h * 0.4, 0.0)
	if camera == null or _sim == null:
		return fallback
	var best: Vector3 = fallback
	var best_d: float = INF
	for f in _sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var d: float = camera.global_position.distance_squared_to(f.global_position)
		if d < best_d:
			best_d = d
			best = f.global_position
	return best


func save_camera_view_slot(idx: int) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var view: Dictionary = {
		"target_x": target.x, "target_y": target.y, "target_z": target.z,
		"radius": radius, "yaw": yaw, "pitch": pitch,
		"fov": float(camera.fov) if camera != null else 55.0,
		"projection": _current_projection_id,
		"ortho_size": float(camera.size) if camera != null else 18.0,
	}
	match idx:
		0: cfg.camera_view_slot_a = view
		1: cfg.camera_view_slot_b = view
		2: cfg.camera_view_slot_c = view
	cfg.save_to_disk()
	_haptic(18)


func recall_camera_view_slot(idx: int) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var view: Dictionary = {}
	match idx:
		0: view = cfg.camera_view_slot_a
		1: view = cfg.camera_view_slot_b
		2: view = cfg.camera_view_slot_c
	if view.is_empty():
		return  # never saved
	_on_photo_angle_jump()
	target = Vector3(float(view.get("target_x", 0.0)),
		float(view.get("target_y", 3.0)), float(view.get("target_z", 0.0)))
	# Macro / close-up slots may sit below the normal orbit floor.
	var min_r: float = CameraController.MACRO_MIN_RADIUS
	radius = clampf(float(view.get("radius", DEFAULT_RADIUS)), min_r, MAX_RADIUS)
	yaw = float(view.get("yaw", DEFAULT_YAW))
	pitch = clampf(float(view.get("pitch", DEFAULT_PITCH)), MIN_PITCH, MAX_PITCH)
	_release_cinematic_follow()
	_auto_orbit = false
	# Restore projection without the snap paths in apply_camera_projection
	# (those reframe the tank and would discard the saved orbit).
	var proj: String = String(view.get("projection", "perspective"))
	_current_projection_id = proj
	if camera != null:
		if proj == "perspective":
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		else:
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = float(view.get("ortho_size", 18.0))
	_apply_camera()
	if view.has("fov"):
		# Persist into cfg so the next FOV sync / projection flip keeps it.
		set_camera_fov(float(view["fov"]))
	_haptic(12)


func set_auto_orbit_speed(v: float) -> void:
	AUTO_ORBIT_SPEED = clampf(v, 0.0, 1.0)


func _pigment_life_for_orbit() -> float:
	if _auto_orbit and AUTO_ORBIT_SPEED > 0.0:
		return 6.0
	return 14.0


func set_camera_fov(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.camera_fov = clampf(v, 20.0, 110.0)
	_sync_camera_fov_for_window()


func _sync_camera_fov_for_window() -> void:
	if camera == null:
		return
	var cfg := _cfg()
	if cfg == null:
		return
	var win_aspect: float = 1536.0 / 864.0
	var win_size: Vector2 = get_viewport().get_visible_rect().size
	if win_size.y > 1.0:
		win_aspect = win_size.x / win_size.y
	var base_fov: float = clampf(float(cfg.camera_fov), 20.0, 110.0)
	var adjusted: float = RenderResolutionAudit.vertical_fov_for_window(base_fov, win_aspect)
	camera.fov = _CameraRig.effective_fov_for_aspect(adjusted, win_aspect)


# Orthographic-projection world-space "size" — analogue of FOV for ortho
# cameras. Larger = wider view (zoom out). Stored on the camera; not
# persisted to TankConfig because perspective is the primary mode and the
# ortho size is recomputed when the user switches projection.
func set_camera_ortho_size(v: float) -> void:
	if camera != null:
		camera.size = clampf(v, 2.0, 80.0)
		if TopdownMotion.is_overhead(self) and _sim != null:
			var cen: Vector2 = _school_centroid_xz()
			target.x = cen.x
			target.z = cen.y
		_apply_camera()


func apply_pond_mode(enable: bool = true) -> void:
	TopdownMotion.pond_active = enable
	TopdownMotion.overhead_yaw_spin = enable
	TopdownMotion.pond_bowl_vignette = enable
	if enable:
		apply_camera_preset("top")
		apply_camera_projection("top_down_ortho")
		call_deferred("_establish_pond_framing")
		if TopdownMotion.should_show_pond_hint():
			call_deferred("_show_pond_view_hint")
	else:
		TopdownMotion.overhead_yaw_spin = false
		TopdownMotion.pond_bowl_vignette = false
	_apply_pond_visuals(enable)
	_haptic(18)


func is_pond_mode() -> bool:
	return TopdownMotion.pond_active


func take_pond_photo() -> void:
	if not TopdownMotion.is_overhead(self):
		apply_pond_mode(true)
	_take_photo()


func _pond_surface_tap(mouse_pos: Vector2) -> bool:
	if _sim == null or not is_pond_mode():
		return false
	if display == null or not display.get_global_rect().has_point(mouse_pos):
		return false
	if _click_hits_interactive_hud(mouse_pos):
		return false
	var hit: Vector3 = _project_to_surface(mouse_pos)
	if hit == INVALID_HIT:
		return false
	if world != null and world.has_method("spawn_glass_tap_ripples"):
		world.spawn_glass_tap_ripples(hit)
	elif world != null and world.has_method("spawn_burst_ripple"):
		world.spawn_burst_ripple(hit, 1.5)
	if _sim.has_method("pulse_startle_bolt"):
		var salience: float = 1.0
		_sim.pulse_startle_bolt(hit, salience)
	_haptic(10)
	# Response magnitudes come from PondMode (BROAD_DIRECTIONS #7); this loop
	# keeps only the part that touches live Fish nodes.
	for f in _sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		if not PondMode.is_in_startle_range(f.position, hit):
			continue
		var prox: float = PondMode.startle_proximity(f.position, hit)
		f._startle_heading = TopdownMotion.startle_radial_dir(f.position, hit, f.heading)
		# max(): a nearer tap may extend a startle already in flight, never cut it.
		f._startle_remaining = maxf(float(f._startle_remaining),
				PondMode.startle_duration(prox))
		f.curiosity_drive = PondMode.startle_curiosity(float(f.curiosity_drive), prox)
	return true


var _pond_conduct_pts: Array = []


func _pond_conduct_add(hit: Vector3) -> void:
	if hit == INVALID_HIT:
		return
	PondMode.record_conduct_point(_pond_conduct_pts, hit)


func _finish_pond_conduct() -> void:
	if not PondMode.conduct_stroke_is_gesture(_pond_conduct_pts):
		_pond_conduct_pts.clear()
		return
	var cfg: TopdownMotion.ConductResult = TopdownMotion.conduct_from_stroke(_pond_conduct_pts)
	var mc := AppServices.music_context()
	if mc != null and mc.has_method("conduct"):
		mc.conduct(cfg.move, cfg.formation)
	if _sim != null and _sim.has_method("set_conduct_anchor"):
		_sim.set_conduct_anchor(cfg.center, cfg.radius)
	_pond_conduct_pts.clear()
	_haptic(14)


func _school_centroid_xz() -> Vector2:
	var fallback := Vector2(target.x, target.z)
	if _sim == null:
		return fallback
	return PondMode.school_centroid_xz(_sim.fish, fallback)


func _establish_pond_framing() -> void:
	if _sim == null or _sim.fish.is_empty():
		return
	target = PondMode.framing_target(target, _school_centroid_xz())
	_apply_camera()


func _show_pond_view_hint() -> void:
	TopdownMotion.mark_pond_hint_shown()
	if _onboarding != null and _onboarding.has_method("show_topdown_hint"):
		_onboarding.show_topdown_hint()
	else:
		_show_photo_toast("Play music for mandala dances · Alt+drag to conduct · F12 postcard · T timelapse")


func _apply_pond_visuals(on: bool) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	cfg.pp_vignette_strength = PondMode.vignette_strength(
			float(cfg.pp_vignette_strength), on)
	if on:
		if world != null:
			var light: DirectionalLight3D = world.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
			if light != null:
				light.rotation_degrees = Vector3(-88.0, 0.0, 0.0)
				light.light_energy = maxf(light.light_energy, 1.15)
			if world.has_method("tick_topdown_surface"):
				world.tick_topdown_surface( 0.0)


# Switch the camera projection. Each mode optionally snaps yaw/pitch to a
# canonical angle so the result reads as "isometric" / "top-down" /etc
# instead of needing the user to dial it in by hand. Pass-through camera
# state is preserved otherwise (target + radius stay put).
# All "looking down" angles are POSITIVE in this codebase's pitch convention
# (y = sin(pitch), so +pitch puts the eye above the target). DEFAULT_PITCH
# is +0.48 for the same reason — see _apply_camera.
const _ISO_YAW: float = -PI * 0.25       # 45° around Y
const _ISO_PITCH: float = 0.6155         # atan(1/sqrt(2)) ≈ 35.26° looking down
const _DIMETRIC_PITCH: float = 0.4636    # atan(1/2) ≈ 26.57° (2:1 tile look)
const _TOPDOWN_PITCH: float = 1.40       # near-vertical, just under MAX_PITCH 1.45

var _current_projection_id: String = "perspective"


func apply_camera_projection(proj_id: String) -> void:
	if camera == null:
		return
	_current_projection_id = proj_id
	match proj_id:
		"perspective":
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			# Restore the user's last FOV if Light panel had one saved.
			var cfg := _cfg()
			if cfg != null:
				camera.fov = float(cfg.get("camera_fov") if cfg.get("camera_fov") != null else 55.0)
		"orthographic":
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			# Pick an ortho size that roughly matches what the current
			# perspective view was showing — uses tank-relative metric so
			# the switch isn't jarring. Falls back to a sensible default.
			_ease_camera_size(_ortho_size_from_tank())
		"isometric":
			_on_photo_angle_jump()
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = _ortho_size_from_tank()
			yaw = _ISO_YAW
			pitch = _ISO_PITCH
			_auto_orbit = false
			_release_cinematic_follow()
			_apply_camera()
			_haptic(15)
		"dimetric":
			_on_photo_angle_jump()
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = _ortho_size_from_tank()
			yaw = _ISO_YAW
			pitch = _DIMETRIC_PITCH
			_auto_orbit = false
			_release_cinematic_follow()
			_apply_camera()
			_haptic(15)
		"top_down_ortho":
			_on_photo_angle_jump()
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			var top_ortho: Dictionary = _topdown_framing()
			target = top_ortho["target"]
			camera.size = float(top_ortho["ortho_size"])
			pitch = _TOPDOWN_PITCH
			yaw = 0.0
			_auto_orbit = false
			_release_cinematic_follow()
			_apply_camera()
			_haptic(12)
		"ortho_elevation":
			_on_photo_angle_jump()
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			var elev: Dictionary = _ortho_elevation_framing()
			target = elev["target"]
			camera.size = float(elev["ortho_size"])
			yaw = 0.0
			pitch = 0.0
			_auto_orbit = false
			_release_cinematic_follow()
			_apply_camera()
			_haptic(12)


func get_camera_projection_id() -> String:
	return _current_projection_id


# Pick a reasonable ortho viewport size from the live tank dimensions.
# Used both on initial projection switch and when the panel needs a
# starting value for the size slider.
func _ortho_size_from_tank() -> float:
	var cfg := _cfg()
	if cfg == null:
		return 18.0
	var tank_h: float = float(cfg.get("tank_height") if cfg.get("tank_height") != null else 7.0)
	var tank_hw: float = float(cfg.get("tank_half_w") if cfg.get("tank_half_w") != null else 8.0)
	return clampf(maxf(tank_h * 1.4, tank_hw * 2.6), 6.0, 60.0)


# VISUAL_TRUTH #385 — true front elevation for layout review (parallel projection).
func _ortho_elevation_framing() -> Dictionary:
	var cfg := _cfg()
	var tank_h: float = float(cfg.get("tank_height")) if cfg != null else 7.0
	var tank_hw: float = float(cfg.get("tank_half_w")) if cfg != null else 8.0
	var tank_hd: float = float(cfg.get("tank_half_d")) if cfg != null else 4.0
	var target_y: float = tank_h * 0.5
	return {
		"target": Vector3(0.0, target_y, 0.0),
		"ortho_size": clampf(maxf(tank_h * 1.08, maxf(tank_hw, tank_hd) * 2.05), 6.0, 60.0),
	}


# TOPDOWN_MOTION #10 — plan-view framing per tank_shape (ortho size + target).
const _TOPDOWN_GLASS_MARGIN: float = 0.35


func _tank_footprint_from_config(cfg: Node) -> TankFootprint:
	var fp := TankFootprint.from_config(cfg)
	if cfg == null:
		return fp
	var tank_h: float = float(cfg.get("tank_height") if cfg.get("tank_height") != null else 7.0)
	fp.tank_height = tank_h
	fp.substrate_y = tank_h * float(cfg.get("substrate_depth_fraction") if cfg.get("substrate_depth_fraction") != null else 0.23)
	fp.water_y = tank_h * float(cfg.get("water_surface_fraction") if cfg.get("water_surface_fraction") != null else 0.93)
	if world != null and world.get("WATER_HEIGHT") != null:
		fp.water_y = float(world.get("WATER_HEIGHT"))
		if world.get("SUBSTRATE_DEPTH") != null:
			fp.substrate_y = float(world.get("SUBSTRATE_DEPTH"))
	return fp


func _topdown_plan_half_extents(fp: TankFootprint) -> Vector2:
	match fp.shape:
		"cylinder", "sphere":
			var rad: float = fp.radius_at_height(fp.water_y, _TOPDOWN_GLASS_MARGIN)
			if rad <= 0.0:
				rad = fp.effective_radius(_TOPDOWN_GLASS_MARGIN)
			return Vector2(rad, rad)
		_:
			return fp.bounding_half_extents(_TOPDOWN_GLASS_MARGIN)


func _topdown_ortho_size_for_extents(half_ext: Vector2, shape: String) -> float:
	var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1536.0, 864.0)
	var aspect: float = maxf(1.0, vp.x / maxf(1.0, vp.y))
	var pad: float = 1.08
	match shape:
		"cylinder", "sphere":
			pad = 1.06
		"hex":
			pad = 1.10
		"triangle":
			pad = 1.12
	var need: float = maxf(half_ext.y, half_ext.x / aspect) * pad
	return clampf(need, 6.0, 60.0)


func _topdown_perspective_radius(half_ext: Vector2, shape: String) -> float:
	var r_plan: float = maxf(half_ext.x, half_ext.y)
	match shape:
		"cylinder", "sphere":
			return clampf(r_plan * 3.05, MIN_RADIUS, MAX_RADIUS)
		"hex":
			return clampf(r_plan * 3.22, MIN_RADIUS, MAX_RADIUS)
		"triangle":
			return clampf(r_plan * 3.32, MIN_RADIUS, MAX_RADIUS)
		_:
			return clampf(r_plan * 3.4, MIN_RADIUS, MAX_RADIUS)


func _topdown_framing() -> Dictionary:
	var cfg := _cfg()
	var fp := _tank_footprint_from_config(cfg)
	var half_ext: Vector2 = _topdown_plan_half_extents(fp)
	var target_y: float = fp.water_y if cfg != null else 6.5
	return {
		"target": Vector3(0.0, target_y, 0.0),
		"ortho_size": _topdown_ortho_size_for_extents(half_ext, fp.shape),
		"radius": _topdown_perspective_radius(half_ext, fp.shape),
	}


func follow_random_fish() -> void:
	if _sim == null:
		return
	var fish_arr: Variant = _sim.get("fish")
	if not (fish_arr is Array) or (fish_arr as Array).is_empty():
		return
	var pool: Array = []
	for f in (fish_arr as Array):
		if is_instance_valid(f):
			pool.append(f)
	if pool.is_empty():
		return
	follow_creature(pool[randi() % pool.size()], FollowMode.CINEMATIC)
	_haptic(12)


func clear_follow_target() -> void:
	clear_follow()


# Add a Camera Views toggle to the right rail at runtime. Keeps the .tscn
# file simple and means the button picks up whatever theme/sizing the rest
# of the cluster uses. Inserted above the existing RailDivider so it sits
# in the "view tools" group (Light / Render / Sound) instead of the modal
# cluster (Library / Adopt / Creator).
func _install_camera_views_rail_button() -> void:
	var cluster_vbox: Node = get_node_or_null("RightRail/RightCluster/VBox")
	if cluster_vbox == null:
		return
	var btn := Button.new()
	btn.name = "CameraViewsToggle"
	btn.tooltip_text = tr("Camera views — presets, projection, FOV (V)")
	btn.custom_minimum_size = Vector2(48, 48)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_toggle_camera_views_panel)
	_UiNavIcons.apply(btn, "camera")
	cluster_vbox.add_child(btn)
	# Place it just above the divider so it groups with the view-tool
	# cluster (Render / Sound / Settings). If the divider isn't found
	# (older scene), it stays at the end which is still discoverable.
	var divider: Node = cluster_vbox.get_node_or_null("RailDivider")
	if divider != null:
		cluster_vbox.move_child(btn, divider.get_index())


# Lazy-build the Camera Views panel and toggle its visibility. Anchored
# bottom-right (above the mobile HUD action row); becomes visible/hidden
# in place. Calls sync_from_main on open so toggles reflect current state.
func _toggle_camera_views_panel() -> void:
	# Photo framing owns the chrome; V / rail must not stack Views on top.
	if _photo_framing:
		return
	if _camera_views_panel == null:
		var script := load("res://scripts/camera_views_panel.gd")
		_camera_views_panel = script.new() as Control
		_camera_views_panel.name = "CameraViewsPanel"
		_camera_views_panel.set("main_ref", self)
		add_child(_camera_views_panel)
		_apply_panel_layout()
	# Right column: opening it closes whatever else sits there (the
	# manager's region exclusivity), so no close_side_panels() here.
	if PanelTheme.is_panel_open(_camera_views_panel):
		_close_camera_views_panel()
		return
	_prepare_panel_open()
	_ui_panels.open(UiPanelManager.PANEL_CAMERA_VIEWS)
	if _camera_views_panel.has_method("sync_from_main"):
		_camera_views_panel.sync_from_main()
	PanelTheme.schedule_couch_focus(_camera_views_panel,
			PackedStringArray(["Front", "Reset", "Follow"]))


# Add a Residents toggle to the right rail. Like Camera Views, it lives in the
# view-tools group (above the divider), built at runtime so it inherits the
# cluster's theme/sizing.
# Rail button for the Mind panel (BROAD_DIRECTIONS #17). Sits next to
# Residents: "which creature" and "what is it thinking" belong together.
func _install_mind_rail_button() -> void:
	var cluster_vbox: Node = get_node_or_null("RightRail/RightCluster/VBox")
	if cluster_vbox == null:
		return
	var btn := Button.new()
	btn.name = "MindToggle"
	btn.tooltip_text = tr("Mind — what the followed creature is thinking (J)")
	btn.custom_minimum_size = Vector2(48, 48)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_toggle_mind_panel)
	_UiNavIcons.apply(btn, "mind")
	cluster_vbox.add_child(btn)
	var divider: Node = cluster_vbox.get_node_or_null("RailDivider")
	if divider != null:
		cluster_vbox.move_child(btn, divider.get_index())


# Lazy-build the Mind panel and toggle it. Reads main's _follow_target, so
# following a creature and reading its mind are the same gesture.
func _toggle_mind_panel() -> void:
	if _mind_panel == null:
		var script := load("res://scripts/mind_panel.gd")
		_mind_panel = script.new() as Control
		_mind_panel.name = "MindPanel"
		_mind_panel.set("main_ref", self)
		add_child(_mind_panel)
		_apply_panel_layout()
	if PanelTheme.is_panel_open(_mind_panel):
		close_mind_panel()
		return
	_prepare_panel_open()
	# Nothing followed yet? Follow something, so the panel has a subject
	# instead of opening onto its empty state.
	if _follow_target == null or not is_instance_valid(_follow_target):
		follow_random_fish()
	# Left column: the manager closes Residents / Chronicle if either is open.
	_ui_panels.open(UiPanelManager.PANEL_MIND)
	if _mind_panel.has_method("refresh"):
		_mind_panel.refresh()
	PanelTheme.schedule_couch_focus(_mind_panel,
			PackedStringArray(["Show inner workings"]))


# Chronicle panel — the tank's history as chapters (L).
func _install_chronicle_rail_button() -> void:
	var cluster_vbox: Node = get_node_or_null("RightRail/RightCluster/VBox")
	if cluster_vbox == null:
		return
	var btn := Button.new()
	btn.name = "ChronicleToggle"
	btn.tooltip_text = tr("Chronicle — the tank's story in chapters (L)")
	btn.custom_minimum_size = Vector2(48, 48)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_toggle_chronicle_panel)
	_UiNavIcons.apply(btn, "chronicle")
	cluster_vbox.add_child(btn)
	var divider: Node = cluster_vbox.get_node_or_null("RailDivider")
	if divider != null:
		cluster_vbox.move_child(btn, divider.get_index())


func _toggle_chronicle_panel() -> void:
	if _chronicle_panel == null:
		var script := load("res://scripts/chronicle_panel.gd")
		_chronicle_panel = script.new() as Control
		_chronicle_panel.name = "ChroniclePanel"
		_chronicle_panel.set("main_ref", self)
		add_child(_chronicle_panel)
		_apply_panel_layout()
	if PanelTheme.is_panel_open(_chronicle_panel):
		close_chronicle_panel()
		return
	_prepare_panel_open()
	_ui_panels.open(UiPanelManager.PANEL_CHRONICLE)
	# Reading position sticks across reopen (panel owns _jump_latest / _pos).
	# Toast "Read it in the Chronicle" calls jump_to_latest() before open.
	if _chronicle_panel.has_method("refresh"):
		_chronicle_panel.refresh()
	PanelTheme.schedule_couch_focus(_chronicle_panel)


# Milestones / trophy room (Y) — VISUAL_TRUTH #432 / #433.
func _install_milestones_rail_button() -> void:
	var cluster_vbox: Node = get_node_or_null("RightRail/RightCluster/VBox")
	if cluster_vbox == null:
		return
	var btn := Button.new()
	btn.name = "MilestonesToggle"
	btn.tooltip_text = tr("Milestones — trophies and goals (Y)")
	btn.custom_minimum_size = Vector2(48, 48)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_toggle_milestones_panel)
	_UiNavIcons.apply(btn, "milestones")
	cluster_vbox.add_child(btn)
	var divider: Node = cluster_vbox.get_node_or_null("RailDivider")
	if divider != null:
		cluster_vbox.move_child(btn, divider.get_index())


func _toggle_milestones_panel() -> void:
	if _milestones_panel == null:
		_ensure_milestones_panel()
	if PanelTheme.is_panel_open(_milestones_panel):
		close_milestones_panel()
		return
	open_milestones_panel()


func _ensure_milestones_panel() -> void:
	if _milestones_panel != null:
		return
	var script := load("res://scripts/milestones_panel.gd")
	_milestones_panel = script.new() as Control
	_milestones_panel.name = "MilestonesPanel"
	_milestones_panel.set("main_ref", self)
	add_child(_milestones_panel)
	_apply_panel_layout()


func open_milestones_panel() -> void:
	_ensure_milestones_panel()
	_prepare_panel_open()
	_ui_panels.open(UiPanelManager.PANEL_MILESTONES)
	if _milestones_panel.has_method("refresh"):
		_milestones_panel.call("refresh")
	PanelTheme.schedule_couch_focus(_milestones_panel)


func close_milestones_panel() -> void:
	if _milestones_panel == null:
		return
	PanelTheme.transition_panel(_milestones_panel, false, "left")
	_sync_rail_toggles()


func _install_residents_rail_button() -> void:
	var cluster_vbox: Node = get_node_or_null("RightRail/RightCluster/VBox")
	if cluster_vbox == null:
		return
	var btn := Button.new()
	btn.name = "ResidentsToggle"
	btn.tooltip_text = tr("Residents — follow & favorite your creatures (K)")
	btn.custom_minimum_size = Vector2(48, 48)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_toggle_residents_panel)
	_UiNavIcons.apply(btn, "residents")
	cluster_vbox.add_child(btn)
	var divider: Node = cluster_vbox.get_node_or_null("RailDivider")
	if divider != null:
		cluster_vbox.move_child(btn, divider.get_index())


# Lazy-build the Residents panel and toggle its visibility. Docks full-height on
# the LEFT so the right-side follow portal stays visible — "browse left, watch
# right". Opening it closes manager side panels so they don't collide.
func _toggle_residents_panel() -> void:
	if _residents_panel == null:
		var script := load("res://scripts/residents_panel.gd")
		_residents_panel = script.new() as Control
		_residents_panel.name = "ResidentsPanel"
		_residents_panel.set("main_ref", self)
		add_child(_residents_panel)
		_apply_panel_layout()
	if PanelTheme.is_panel_open(_residents_panel):
		_close_residents_panel()
		return
	_prepare_panel_open()
	_ui_panels.close_modal()
	_ui_panels.open(UiPanelManager.PANEL_RESIDENTS)
	if _residents_panel.has_method("sync_from_main"):
		_residents_panel.sync_from_main()
	# Prefer nav / tools — not the search LineEdit (typing focus on couch).
	PanelTheme.schedule_couch_focus(_residents_panel,
			PackedStringArray(["Cinema", "Shuffle", "Lead", "▶"]))


# Camera tuning re-exported from CameraController (single source of truth — the
# orbit/pan/dolly math now lives there; these aliases keep main's other
# references, e.g. persistence clamps, pointed at the same values). #2 / 0B.
const SENSITIVITY: float = CameraController.SENSITIVITY
const ZOOM_FACTOR: float = CameraController.ZOOM_FACTOR
const MIN_RADIUS: float = CameraController.MIN_RADIUS
const MAX_RADIUS: float = CameraController.MAX_RADIUS
const MIN_PITCH: float = CameraController.MIN_PITCH
const MAX_PITCH: float = CameraController.MAX_PITCH
const PAN_SPEED: float = 6.0
# Auto-orbit angular speed (rad/sec). Now a var so the Camera Views panel
# can tune it live; default mirrors the old const value.
var AUTO_ORBIT_SPEED: float = 0.08
# Camera Views panel instance (lazy-built in _ready).
var _camera_views_panel: Control = null
# Residents panel instance (lazy-built on first toggle).
var _residents_panel: Control = null

var _orbiting: bool = false
# Drag gesture state. When a mouse button goes down we lock in which mode the
# drag is operating in for its lifetime. That avoids the gesture flipping
# mid-drag if the user accidentally chords a second button.
#   "orbit" - LMB drag, rotate camera around target (Maya style LMB tumble)
#   "pan"   - MMB or Shift+LMB drag, slide the target perpendicular to view
#   "dolly" - RMB drag, push/pull camera in/out (vertical mouse Y = radius)
var _drag_mode: String = ""
var _last_mouse: Vector2 = Vector2.ZERO
var _drag_start: Vector2 = Vector2.ZERO  # to distinguish click from drag
var _drag_total: float = 0.0
var _stir_last: Vector3 = Vector3.INF
var _stir_ripple_cd: float = 0.0
var _sprinkle_held: float = 0.0
var _sprinkle_cd: float = 0.0
var _sprinkling: bool = false
var _drag_button: int = 0  # which button initiated; used for click-vs-drag dispatch
# Orbit/zoom inertia — short ease-out after drag stops (#196).
var _cam_spin_yaw: float = 0.0
var _cam_spin_pitch: float = 0.0
var _cam_zoom_vel: float = 0.0
# Queued log-zoom from wheel / pinch, drained at a bounded rate in _process so
# a trackpad's event flood and a mouse wheel's few notches feel the same.
var _zoom_budget: float = 0.0
# Screen point the pending zoom should stay anchored to. Zooming toward the
# orbit centre makes whatever you were looking at slide out of frame, which is
# most of why trackpad zoom felt wrong.
var _zoom_anchor_px: Vector2 = Vector2.INF
# Set on a Shift+LMB press; consumed on release if the pointer never moved far
# enough to count as a pan drag.
var _shift_startle_armed: bool = false
const _CAM_SPIN_DECAY: float = 9.5
const _CAM_SPIN_GAIN: float = 1.0
# macOS trackpad sprays many wheel events — count bursts to soften steps.
var _auto_orbit: bool = false
var _auto_orbit_phase: float = 0.0
var _key_orbit_gain: float = 0.0
var _auto_orbit_was_pressed: bool = false
const PAN_MOUSE_SENSITIVITY: float = CameraController.PAN_MOUSE_SENSITIVITY
const DOLLY_MOUSE_SENSITIVITY: float = CameraController.DOLLY_MOUSE_SENSITIVITY
# Follow-cam: when set, camera target tracks this Node3D.
var _follow_target: Node3D = null
# Set true when an LMB-down event lands on a creature (picking dispatch in
# `_input`). The `_process` polling reads `Input.is_mouse_button_pressed` —
# event handling can't stop polling, so without this flag the same press
# ALSO starts an orbit drag and every creature click spun the camera.
# Cleared the next frame LMB releases.
var _suppress_drag_until_release: bool = false
var _press_skip_feed: bool = false

# Couch / DualSense: center reticle + aquascape paint hold.
var _gamepad_reticle: Control = null
var _gamepad_reticle_dot: ColorRect = null
var _gamepad_paint_held: bool = false
var _gamepad_r3_armed: bool = false
var _gamepad_r3_did_hold: bool = false
var _gamepad_aquascape_tip_shown: bool = false
var _gamepad_menu: Control = null

# Aquascape sculpting (terrain, hardscape, trim, unified undo).
var _aquascape := AquascapeController.new()
var _aquascape_view_bar: PanelContainer = null
var _aquascape_saved_camera: Dictionary = {}
const _AQUASCAPE_BUILD_PLANE_TOOLS: Array[String] = [
	"block", "eraser", "object", "eyedropper", "line", "box", "paste",
]
const INVALID_HIT: Vector3 = Vector3(INF, INF, INF)
# Walkthrough pause uses TimeAuthority reason "walkthrough" (REFINEMENT_II #73).
# Screen-space pick radius in SubViewport pixels (what you click on screen).
const PICK_RADIUS_PX: float = 48.0
# Desktop LMB: tight radius so open-water clicks feed instead of snapping to fish.
const PICK_RADIUS_PX_CLICK: float = 26.0
const PORTAL_PICK_RADIUS_PX: float = 72.0
# Fingers are less precise than a mouse cursor — bump the pick radius up so
# small fish are tappable. Applied in _pick_creature_at_viewport when touch
# is the active input source.
const PICK_RADIUS_PX_TOUCH: float = 110.0
const RAY_PICK_RADIUS: float = 2.0

# ---- Touch input state ----
# Active touch points keyed by finger index → current screen position.
var _touches: Dictionary = {}
var _touch_prev: Dictionary = {}  # previous frame positions for delta calc
# Pinch zoom: distance between two fingers on the previous frame.
var _pinch_distance: float = 0.0
# Tap detection: time and position when the first finger went down.
var _tap_start_time: float = 0.0
var _tap_start_pos: Vector2 = Vector2.ZERO
var _tap_moved: float = 0.0  # cumulative drag distance since touch-down
# Double-tap detection.
var _last_tap_time: float = -1.0
var _last_tap_pos: Vector2 = Vector2.ZERO
const DOUBLE_TAP_WINDOW: float = 0.4  # seconds
const DOUBLE_TAP_RADIUS: float = 40.0  # pixels
# Long-press detection.
var _long_press_fired: bool = false
const LONG_PRESS_TIME: float = 0.5  # seconds
const TAP_MAX_MOVE: float = 20.0  # pixels; beyond this it's a drag, not a tap
const TAP_MAX_TIME: float = 0.25  # seconds
# Camera-motion deadzone. A drag has to move at least DRAG_DEADZONE_PX before
# orbit/pan/dolly start applying. Without this, every tap that drifts a pixel
# or two between touch-down and lift micro-rotates the camera AND eats the
# tap event — the most common "this feels unfinished" mobile bug. 8dp is the
# Material guideline for "touch slop".
const DRAG_DEADZONE_PX: float = CameraController.DRAG_DEADZONE_PX
# Set once per drag-start; flips true the moment cumulative motion crosses
# DRAG_DEADZONE_PX. Camera-motion code only fires when this is true.
var _drag_committed: bool = false
# Touch sensitivity (slightly higher than mouse because fingers are less precise).
const TOUCH_ORBIT_SENSITIVITY: float = 0.004
const TOUCH_PAN_SENSITIVITY: float = 0.015
# Flag: true while any finger is touching the screen. Used to suppress
# mouse-polling so emulated mouse events from touch don't double-fire.
var _touch_active: bool = false
var _last_touch_event_msec: int = 0
# Mobile HUD reference (wired in _ready if the node exists).
var _mobile_hud: Control = null

# ---- Two-finger twist gesture ----
# Angle (radians) between the two touching fingers on the previous frame.
# Compared against current angle in _handle_screen_drag to compute a delta
# we apply to camera yaw.
var _pinch_angle: float = 0.0
const TWIST_SENSITIVITY: float = 1.2  # multiplier on the raw radian delta

# ---- Edge swipe to open settings panel ----
# When a single touch lands within EDGE_SWIPE_TRIGGER_PX of the right screen
# edge AND the user then drags > EDGE_SWIPE_MIN_PX to the left, we toggle
# settings. Set on touch-down, cleared on lift or once consumed.
var _edge_swipe_active: bool = false
var _edge_swipe_start_x: float = 0.0
const EDGE_SWIPE_TRIGGER_PX: float = 28.0
const EDGE_SWIPE_MIN_PX: float = 80.0

# ---- Focus-out / background pause ----
# Stash time_scale when the OS sends FOCUS_OUT (user switched apps / locked
# screen). Restored on FOCUS_IN. We bail out gracefully if a pause was
# already in effect (aquascape mode, manual pause) so we don't clobber it.
var _focus_paused: bool = false
var _focus_saved_time_scale: float = 1.0

# ---- Aquascape radial menu (mobile only) ----
# Replaces the long-press-toggles-auto-orbit gesture WHEN in aquascape mode,
# so a long-press near a finger pops up a 4-tool wheel (dirt/stone/wood/dig).
# Tap an icon to select tool; tap outside to dismiss.
var _radial_menu: Control = null

# ---- Tutorial overlay ----
# Shown on first mobile launch; dismissed by tapping OK, persisted via
# TankConfig.tutorial_seen so it never returns.
var _intro_dialog_queue: Node = null
var _tutorial_overlay: Control = null

# ---- Welcome-back toast (time-skip recap) ----
# Floating Label shown briefly on resume when we detect the user was away.
var _welcome_label: Label = null
# Compatibility fields for older discovery-toast UI flow.
# Current path routes discovery events through notification toasts, but keeping
# these declarations avoids parser/runtime issues if older references remain.
var _discovery_toast: Control = null
var _discovery_toast_tween: Tween = null

# ---- Notification center + toast feed ----
const NOTIF_MAX_HISTORY: int = 300
const NOTIF_TOAST_MAX_ACTIVE: int = 2
const NOTIF_SEVERITY_INFO: String = "info"
const NOTIF_SEVERITY_IMPORTANT: String = "important"
const NOTIF_SEVERITY_CRITICAL: String = "critical"

var _notifications: Array[Dictionary] = []
var _notification_next_id: int = 1
var _notification_story_idx: int = 0
var _notification_toast_queue: Array[Dictionary] = []
var _notification_toast_active: int = 0
var _toast_recent_keys: Dictionary = {}

var _notifications_panel: NotificationsPanel = null
var _notifications_toast_layer: Control = null

var _water_alert_low_o2_active: bool = false
var _water_alert_ammonia_active: bool = false
var _water_alert_nitrite_active: bool = false

var _welcome_toast_tween: Tween = null

# Panel exclusivity + modal backdrop.
var _ui_panels: UiPanelManager = UiPanelManagerScript.new()

# Consolidated rail (5 groups).
var _rail_create_btn: Button = null
var _rail_world_btn: Button = null
var _rail_appearance_btn: Button = null
var _rail_system_btn: Button = null
var _rail_alerts_btn: Button = null
var _rail_flyout: PanelContainer = null
var _rail_flyout_vbox: VBoxContainer = null
var _notif_badge: Label = null

# Cheat sheet + first-session coachmarks.
var _cheat_sheet: Control = null
var _coachmark_overlay: Control = null
var _coachmark_step: int = 0
var _onboarding: Node = null

# Tap-to-feed: pick food in the footer dock; click/tap water to drop.
var _feed_subtype: int = WasteParticle.FOOD_SUB_PELLET
var _feed_dock: HBoxContainer = null
var _empty_tank_prompt: Label = null
var _feed_btns: Array[Button] = []
var _feed_toast_panel: PanelContainer = null
var _feed_toast: Label = null
var _feed_toast_tween: Tween = null
var _feed_hint_shown: bool = false
var _feed_dock_refresh_t: float = 0.0
var _feed_dock_was_hungry: bool = false
var _feed_dock_lbl: Label = null

# PLAYER_WISH #1 — Care dock (water change + filter rinse) beside Feed.
var _care_dock: HBoxContainer = null
var _care_water_btn: Button = null
var _care_filter_btn: Button = null
var _care_toast_cooldown_t: float = 0.0

# PLAYER_WISH #81/#121 — shared corner toast (photo / autosave / care).
var _status_toast: Control = null
var _status_toast_tween: Tween = null

# COMMS_AI foundations — shared toast/quiet/return/death policy state.
var _comms_state: Dictionary = {}
var _comms_session_start_s: float = 0.0
var _comms_pending_consent: Variant = null  # null | bool (needs_download)
var _comms_consent_timer_armed: bool = false
var _comms_tier_chip_shown: bool = false
var _comms_death_flush_armed: bool = false
# Bundled-info consent is folded into north-star when that intro is still due.
var _guardian_bundled_via_north_star: bool = false


# Memoised TankConfig autoload handle. main.gd resolved the "/root/TankConfig"
# scene path in ~85 places, several of them inside _process(), so every
# rendered frame paid for path resolution to a node that is created once at
# boot and never moves.
var _cfg_cache: Node = null


func _cfg() -> Node:
	if _cfg_cache != null and is_instance_valid(_cfg_cache):
		return _cfg_cache
	if is_inside_tree():
		_cfg_cache = AppServices.tank_config()
	else:
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree and (ml as SceneTree).root != null:
			_cfg_cache = AppServices.tank_config()
	return _cfg_cache


func _is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


func _is_touch_active() -> bool:
	if _touch_active and _last_touch_event_msec > 0 \
			and (Time.get_ticks_msec() - _last_touch_event_msec) > 650:
		_touches.clear()
		_touch_prev.clear()
		_touch_active = false
		_pinch_distance = 0.0
		_pinch_angle = 0.0
	return _touch_active


func _ready() -> void:
	_DartTrailPoolScript.reset_for_test()
	PanelTheme.install_check_icons()
	MainUiRefs.bind_from(self)
	_ui_panels.setup(self)
	_apply_safe_area()
	_apply_footer_layout()
	_apply_rail_dock_layout()
	_apply_panel_layout()
	ShaderUniformLedger.set_debug(OS.is_debug_build())
	# Apply render-config values BEFORE the SubViewport assigns its texture
	# so the resolution change takes effect.
	_ensure_post_pipeline()
	_use_flow_cpu = OS.get_environment("LOOK_FLOW_CPU") == "1"
	_apply_render_config()
	VoxelMat.warm_shader_variants(_cfg())
	_RenderLook.warm_passes()
	VoxelMat.refresh_fauna_rims()
	_wire_post_textures()
	# Restore camera state if we saved it before a scene reload. Otherwise
	# fall back to defaults set at declaration.
	_restore_camera_state()
	_apply_portrait_camera_defaults_if_unsaved()
	_apply_camera()
	# Subscribe to SimDriver stats - they emit at ~1Hz with the ecosystem snapshot.
	await get_tree().process_frame
	if world != null:
		_sim = world.get_node_or_null("SimDriver")
	if _sim != null and _sim.has_signal("stats_changed"):
		_sim.connect("stats_changed", _on_stats_changed)
	if _sim != null and _sim.has_signal("eco_event"):
		_sim.connect("eco_event", _on_eco_event)
	if _sim != null and _sim.has_signal("creature_removed"):
		_sim.connect("creature_removed", _on_creature_removed)
		if not _sim.is_connected("creature_added", _on_creature_added):
			_sim.connect("creature_added", _on_creature_added)
	# Achievements follow the same 1 Hz stats signal (BROAD_DIRECTIONS #2),
	# and surface as in-game milestones on every platform (#3).
	var steam_svc: Node = AppServices.steam_service()
	if steam_svc != null and steam_svc.has_method("attach_sim"):
		steam_svc.attach_sim(_sim)
		var ach: Variant = steam_svc.get("achievements")
		if ach != null and (ach as Node).has_signal("milestone_earned") \
				and not (ach as Node).is_connected("milestone_earned", _on_milestone_earned):
			(ach as Node).connect("milestone_earned", _on_milestone_earned)
	if _sim != null and _sim.has_signal("favorites_changed"):
		_sim.connect("favorites_changed", _refresh_favorite_halos)
		_refresh_favorite_halos.call_deferred()
	if _sim != null and _sim.has_signal("guardian_spoke"):
		_sim.connect("guardian_spoke", _on_guardian_spoke)
	if _sim != null and _sim.has_signal("guardian_recap_streaming"):
		_sim.connect("guardian_recap_streaming", _on_guardian_recap_streaming)
	if _sim != null and _sim.has_signal("fish_thought_spoke"):
		_sim.connect("fish_thought_spoke", _on_fish_thought_spoke)
	if _sim != null and _sim.has_signal("fish_voiced_wake"):
		_sim.connect("fish_voiced_wake", _on_fish_voiced_wake)
	var glm := AppServices.guardian_llm()
	if glm != null and glm.has_signal("status_changed"):
		glm.status_changed.connect(_on_guardian_llm_status)
	if glm != null and glm.has_signal("consent_required"):
		if not glm.consent_required.is_connected(_on_guardian_consent_required):
			glm.consent_required.connect(_on_guardian_consent_required)
	# Hook rail buttons through the panel manager (exclusivity + modal backdrop).
	if settings_toggle != null:
		settings_toggle.pressed.connect(func(): _ui_toggle_side(UiPanelManager.SIDE_SETTINGS))
	if render_toggle != null:
		render_toggle.pressed.connect(func(): _ui_toggle_side(UiPanelManager.SIDE_RENDER))
	if sound_toggle != null:
		sound_toggle.pressed.connect(func(): _ui_toggle_side(UiPanelManager.SIDE_SOUND))
	if adopt_toggle != null:
		adopt_toggle.pressed.connect(func(): _ui_toggle_modal(UiPanelManager.MODAL_ADOPT))
	if library_toggle != null:
		library_toggle.pressed.connect(func(): _ui_toggle_modal(UiPanelManager.MODAL_LIBRARY))
	if creature_creator_toggle != null:
		creature_creator_toggle.pressed.connect(func(): _ui_toggle_modal(UiPanelManager.MODAL_CREATOR))
	if notifications_toggle != null:
		notifications_toggle.pressed.connect(func(): _ui_toggle_side(UiPanelManager.SIDE_NOTIFICATIONS))
	# Insert a discoverable Camera Views rail button. Programmatic rather
	# than in the .tscn so it picks up the same VBox styling and adapts to
	# whatever rail dock the player ends up on. Inserted just above the
	# RailDivider so it lives in the "view tools" group alongside the
	# Light / Render / Sound toggles instead of the Modal cluster.
	_install_camera_views_rail_button()
	_install_residents_rail_button()
	_install_mind_rail_button()
	_install_chronicle_rail_button()
	_install_milestones_rail_button()
	_setup_panel_close_hooks()
	if walkthrough_overlay != null and walkthrough_overlay.has_method("setup"):
		walkthrough_overlay.setup(self)
		call_deferred("_maybe_start_walkthrough")
		call_deferred("_maybe_open_aquascape_on_load")
	_onboarding = OnboardingRuntimeScript.new()
	_onboarding.setup(self)
	add_child(_onboarding)
	_onboarding.ensure_ui(self)
	var species_lib := AppServices.species_library()
	if species_lib != null and species_lib.has_signal("species_discovered"):
		species_lib.species_discovered.connect(_on_species_discovered)
	if aquascape_toggle != null:
		aquascape_toggle.pressed.connect(_toggle_aquascape)
	if menu_button != null:
		menu_button.pressed.connect(_on_back_to_menu)
	_add_immersive_toggle_button()
	_aquascape.setup(self, camera, world, aquascape_palette)
	_aquascape.mode_changed.connect(_sync_viewport_update_mode)
	call_deferred("_refresh_aquascape_build_appearance")
	_ensure_aquascape_view_bar()
	_sync_aquascape_view_bar()
	_sync_viewport_update_mode(_aquascape.is_active)
	call_deferred("_fade_in_from_black")
	
	if portal_toggle != null:
		portal_toggle.pressed.connect(_toggle_portal)
	if portal_display != null:
		# PiP zooms the main tank render — no second 3D camera needed.
		portal_display.texture = sub_viewport.get_texture()
		if portal_display.material is ShaderMaterial:
			_portal_mat = portal_display.material as ShaderMaterial

	# ---- Top HUD: build stat chips, apply responsive layout, watch resizes ----
	_setup_hud_styling()
	_setup_footer_bar()
	_setup_feed_dock()
	_setup_care_dock()
	call_deferred("_maybe_feed_hint")
	_setup_speed_hud()
	_refresh_controls_hint()
	_add_tank_lights_toggle()
	_ensure_notifications_ui()
	_build_hud_chips()
	_ensure_day_clock()
	_clear_stuck_photo_look()
	_setup_rail_groups()
	_on_viewport_resized()
	get_viewport().size_changed.connect(_on_viewport_resized)

	# Re-layout the display once the window has its final size. On first
	# launch the initial pass can run before the window is fully sized,
	# which leaves integer-upscale letterboxing clipped to a corner.
	call_deferred("_apply_display_layout")

	# ---- Mobile setup ----
	if _is_mobile():
		_pick_device_tier_if_unset()
		_setup_mobile_ui()
		# Drop the physics tick rate. SimDriver._physics_process gates on its
		# own SIM_DT accumulator (10Hz), so a 60Hz physics_process spends
		# most ticks doing nothing but waking the CPU. 30Hz on mobile lets
		# the chip coast between sim ticks and noticeably reduces thermal
		# load on devices like the Pixel that throttle aggressively.
		Engine.physics_ticks_per_second = 30
	call_deferred("_maybe_show_tutorial")
	call_deferred("_sync_speed_hud")
	# Always apply the fps cap (works on desktop too, so the user can choose
	# a 60-fps lock to reduce GPU heat). Mobile gets a 60-fps default on first
	# launch if no cap has been set.
	_apply_fps_cap()
	# COMMS #281 — session clock for consent deferral.
	_comms_session_start_s = Time.get_ticks_msec() / 1000.0
	# Welcome-back waits until after save restore so away recap can XOR it
	# (COMMS #241). Flush runs after load attempt.
	# Tank state restore. Defers a frame so world.gd._ready has fully run
	# (substrate exists, roots are set up, plants_root etc. are wired) before
	# we start spawning entities into it.
	if _sim != null:
		call_deferred("_try_load_saved_state")
	else:
		call_deferred("_flush_return_welcome_if_needed")
	call_deferred("_maybe_show_sentience_intro")
	call_deferred("_maybe_show_voice_tier_chip")
		
	_build_portal_info_ui()
	_build_follow_thought_ui()
	if _rail_vbox != null and _onboarding != null:
		_onboarding.install_help_rail_button(_rail_vbox)

	_setup_gamepad()


func _toggle_portal() -> void:
	if _follow_mode == FollowMode.PIP:
		clear_follow()
	else:
		# Open the magnifier. Keep the current target if we were in cinematic
		# (demotes to PiP); otherwise the portal opens empty awaiting a pick.
		_follow_mode = FollowMode.PIP
		if portal_container != null:
			portal_container.visible = true
		if portal_hint != null:
			portal_hint.visible = _follow_target == null
		_update_portal_pip()
		_sync_rail_toggles()
		follow_target_changed.emit(_follow_target)
	print_verbose("[walstad_loom] PiP portal %s" % ("OPEN" if _follow_mode == FollowMode.PIP else "CLOSED"))


func _restore_camera_state() -> void:
	# Pull preserved camera yaw/pitch/radius/target from TankConfig if the
	# user has saved it (i.e. they Applied settings at least once and we
	# stashed the current view before reload).
	var cfg := _cfg()
	if cfg == null or not cfg.camera_state_saved:
		return
	yaw = float(cfg.camera_yaw)
	pitch = float(cfg.camera_pitch)
	radius = float(cfg.camera_radius)
	# Saved views from extreme scroll-zoom can pin the camera inside the glass,
	# and the brief 11.8 hero default was too tight — bump stale close saves.
	var d: Dictionary = _default_camera_for_tank()
	var hero_r: float = float(d["radius"])
	var sane_min: float = maxf(MIN_RADIUS, hero_r * 0.45)
	if radius < sane_min or radius < hero_r * 0.72:
		radius = hero_r
	target = Vector3(
		float(cfg.camera_target_x),
		float(cfg.camera_target_y),
		float(cfg.camera_target_z),
	)
	if camera != null and cfg.get("camera_fov") != null:
		camera.fov = clampf(float(cfg.camera_fov), 20.0, 110.0)


func _apply_portrait_camera_defaults_if_unsaved() -> void:
	var cfg := _cfg()
	if cfg == null or cfg.camera_state_saved:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1536, 864)
	var portrait: bool = vp.y > vp.x * 1.02
	var tank_h: float = float(cfg.get("tank_height")) if cfg.get("tank_height") != null else 7.0
	var tank_hw: float = float(cfg.get("tank_half_w")) if cfg.get("tank_half_w") != null else 8.0
	var tall: bool = tank_h > tank_hw * 1.6
	if not _is_mobile() and not (portrait and tall):
		return
	# Use the shape-aware defaults helper. It already knows that a cylinder
	# in a portrait viewport wants different framing from a box in landscape,
	# and tracks the tank's actual height/half-width, so users get a tight
	# default crop regardless of which orientation they picked at new-tank
	# time. Falls through to the landscape defaults on a landscape phone.
	var d: Dictionary = _default_camera_for_tank()
	target = d["target"]
	radius = d["radius"]
	yaw = d["yaw"]
	pitch = d["pitch"]


# Called by the settings + render panels just before they call
# reload_current_scene(). Stashes the current view so we can restore it
# in the next _ready().
func save_camera_state() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	cfg.camera_yaw = yaw
	cfg.camera_pitch = pitch
	cfg.camera_radius = radius
	cfg.camera_target_x = target.x
	cfg.camera_target_y = target.y
	cfg.camera_target_z = target.z
	if camera != null:
		cfg.camera_fov = camera.fov
	cfg.camera_state_saved = true
	cfg.save_to_disk()


func _ensure_look_signal(cfg: Node) -> void:
	if _look_signal_hooked or cfg == null or not cfg.has_signal("look_changed"):
		return
	cfg.look_changed.connect(_on_look_changed)
	_look_signal_hooked = true


var _moment_wait: float = 1.5


func _tick_moments(dt: float) -> void:
	_moment_wait -= dt
	if _moment_wait > 0.0 or _sim == null:
		return
	_moment_wait = 2.2
	var cfg := _cfg()
	if cfg == null:
		return
	var flags: String = String(cfg.get("moment_flags"))
	var next_flags: String = flags
	var age_days: float = float(_sim.get("tank_age_s")) / 864.0 if _sim.get("tank_age_s") != null else 0.0
	var phase: float = fposmod(float(_sim.day_phase), 1.0) if _sim.get("day_phase") != null else 0.25
	if _Moments.first_dawn(age_days, phase, flags):
		next_flags = _Moments.add_flag(next_flags, "first_dawn")
		if world != null and world.has_method("ramp_opening_lights"):
			world.ramp_opening_lights(8.0)
		var dawn_audio := get_node_or_null("AmbientAudio")
		if dawn_audio != null and dawn_audio.has_method("play_bell_pluck"):
			dawn_audio.play_bell_pluck(220.0, 0.035, 1.6)
			dawn_audio.play_bell_pluck(330.0, 0.028, 1.9)
		_push_notification("story", "info", "First light", "The tank has its first dawn.", true)
	var night: float = 1.0 if (phase < 0.18 or phase > 0.78) else 0.0
	if world != null and world.has_method("spawn_night_visitor") and _Moments.visitor_due(night, randf()):
		world.spawn_night_visitor()
	var dusk: float = clampf(1.0 - absf(phase - 0.5) / 0.12, 0.0, 1.0)
	var school: int = 0
	for f in _sim.fish:
		if not is_instance_valid(f):
			continue
		var pat: String = String(f.get("swim_pattern"))
		if pat == "school" or pat == "shoal" or float(f.get("schooling_strength")) > 0.4:
			school += 1
	if _Moments.perfect_moment(dusk, school, flags):
		next_flags = _Moments.add_flag(next_flags, "photo_hint")
		_push_notification("story", "info", "The light is right", "Take a photo.", true)
	_tick_recognition()
	if next_flags != flags:
		cfg.set("moment_flags", next_flags)
		if cfg.has_method("request_save_to_disk"):
			cfg.request_save_to_disk()


func _tick_recognition() -> void:
	if _sim == null:
		return
	var hour: int = int(Time.get_datetime_dict_from_system().get("hour", -1))
	var usual: int = int(_sim.usual_feed_hour()) if _sim.has_method("usual_feed_hour") else -1
	if _Moments.at_feed_hour(hour, usual):
		var mouse: Vector2 = get_viewport().get_mouse_position() if get_viewport() != null else Vector2.ZERO
		var hit: Vector3 = _project_to_surface(mouse)
		if hit != INVALID_HIT:
			for f in _sim.fish:
				if not is_instance_valid(f) or f.get("_dying") == true:
					continue
				var dx: float = f.position.x - hit.x
				var dz: float = f.position.z - hit.z
				if dx * dx + dz * dz > 10.0:
					continue
				f._interest_target = hit
				f._interest_remaining = 1.2
	if _follow_target != null and is_instance_valid(_follow_target):
		_follow_target.set_meta("_keeper_glance", 1.4)


func _mark_keeper_moment() -> void:
	if _day_clock != null and _day_clock.has_method("add_keeper_mark") and _sim != null \
			and _sim.get("day_phase") != null:
		_day_clock.add_keeper_mark(float(_sim.day_phase))


func fade_moment() -> void:
	if display == null:
		return
	display.modulate.a = 0.86
	var tw := create_tween()
	tw.tween_property(display, "modulate:a", 1.0, 0.4)


func _remember_moment_before() -> void:
	var cfg := _cfg()
	if cfg == null or _sim == null:
		return
	var day: int = int(_sim.sim_day()) if _sim.has_method("sim_day") else 0
	var n: int = _sim.fish.size() if _sim.get("fish") != null else 0
	cfg.set("moment_before", "%d fish, day %d" % [n, day])
	if cfg.has_method("request_save_to_disk"):
		cfg.request_save_to_disk()


func _moment_return_pair() -> String:
	var cfg := _cfg()
	if cfg == null or _sim == null:
		return ""
	var before: String = String(cfg.get("moment_before"))
	var day: int = int(_sim.sim_day()) if _sim.has_method("sim_day") else 0
	var n: int = _sim.fish.size() if _sim.get("fish") != null else 0
	return _Moments.return_pair(before, "%d fish, day %d" % [n, day])


func _sync_listen_mix() -> void:
	var audio := get_node_or_null("AmbientAudio")
	if audio == null or not audio.has_method("set_listen_underwater"):
		return
	var macro: bool = false
	var cfg := _cfg()
	if cfg != null:
		macro = bool(cfg.get("photo_macro_mode"))
	audio.set_listen_underwater(_follow_target != null or macro)


func _on_look_changed(_look_id: String) -> void:
	_apply_render_config()
	preload("res://scripts/ui_sfx.gd").play("look")


func _mat_has_uniform(mat: ShaderMaterial, param: String) -> bool:
	if mat == null or mat.shader == null:
		return false
	var sid := mat.shader.get_instance_id()
	var names: Dictionary = _uniform_name_cache.get(sid, {}) as Dictionary
	if not bool(names.get("__ready", false)):
		names = {"__ready": true}
		for u in mat.shader.get_shader_uniform_list():
			names[String(u.get("name", ""))] = true
		_uniform_name_cache[sid] = names
	return bool(names.get(param, false))


var _post_uniform_cache: Dictionary = {}
var _gather_creatures_scratch: Array = []
var _gather_seen_scratch: Dictionary = {}
var _hover_pick_t: float = 0.0
var _hover_pick_mouse: Vector2 = Vector2(-9999.0, -9999.0)
var _hover_creature_cached: Node = null


func _set_post_uniform(mat: ShaderMaterial, param: StringName, value: Variant) -> void:
	if not _mat_has_uniform(mat, String(param)):
		return
	var mid: int = mat.get_instance_id()
	var bucket: Dictionary = _post_uniform_cache.get(mid, {}) as Dictionary
	if bucket.has(param):
		var prev: Variant = bucket[param]
		if typeof(prev) == typeof(value):
			if value is float:
				if absf(float(prev) - float(value)) < 1e-5:
					return
			elif prev == value:
				return
	bucket[param] = value
	_post_uniform_cache[mid] = bucket
	mat.set_shader_parameter(param, value)


func _bind_look_pass(look_id: String, tier: int) -> void:
	if not is_instance_valid(_post_display):
		return
	var bypass_cfg := _cfg()
	var use_bypass: bool = look_id == "pixel" and bypass_cfg != null and not bool(bypass_cfg.get("palette_enabled"))
	var shader: Shader = load("res://shaders/palette_bypass.gdshader") as Shader if use_bypass \
			else _RenderLook.pass_shader_for(look_id, tier)
	if shader == null:
		return
	var mat: ShaderMaterial = _look_materials.get(look_id) as ShaderMaterial
	if mat == null:
		if look_id == "pixel" and _post_display.material is ShaderMaterial:
			mat = _post_display.material as ShaderMaterial
		else:
			mat = ShaderMaterial.new()
		_look_materials[look_id] = mat
	if mat.shader != shader:
		mat.shader = shader
	var flat := float(_RenderLook.entry(look_id).get("flatten", 0.0))
	RenderingServer.global_shader_parameter_set("iaq_look_flat", flat)
	RenderingServer.global_shader_parameter_set("iaq_look_id",
		float(_RenderLook.SHADER_IDS.get(look_id, 0)))
	if _post_display.material != mat:
		_post_display.material = mat
		_last_written_palette_tint = Vector3(-999.0, -999.0, -999.0)
	var cb_cfg := _cfg()
	var cb_mode: String = "none"
	if cb_cfg != null:
		cb_mode = String(cb_cfg.get("colorblind_palette"))
	var cvd: Array = AestheticsRuntime.cvd_rows(cb_mode)
	_set_post_uniform(mat, &"cvd_row0", cvd[0])
	_set_post_uniform(mat, &"cvd_row1", cvd[1])
	_set_post_uniform(mat, &"cvd_row2", cvd[2])


func _apply_look_filter(look_id: String) -> void:
	var filt: CanvasItem.TextureFilter = _RenderLook.filter_mode(look_id) as CanvasItem.TextureFilter
	if is_instance_valid(_post_display):
		_post_display.texture_filter = filt
	if display != null:
		display.texture_filter = filt


func _apply_finish_pass(look_id: String) -> void:
	if display == null:
		return
	var cfg := _cfg()
	if cfg != null and _display_glass_active(cfg) \
			and not _RenderLook.allows_finish(look_id, "crt"):
		if display.material != null:
			display.material = null
		return
	var shader: Shader = _RenderLook.finish_shader_for(look_id)
	if shader == null:
		if display.material != null:
			display.material = null
		return
	var mat: ShaderMaterial = _finish_materials.get(look_id) as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		_finish_materials[look_id] = mat
	if mat.shader != shader:
		mat.shader = shader
	display.material = mat
	var win := get_viewport().get_visible_rect().size
	_set_post_uniform(mat, &"display_resolution", win)
	_sync_photo_stamps()


func _photo_glyph_index(ch: String) -> float:
	if ch.length() != 1:
		return -1.0
	var code := ch.unicode_at(0)
	if code >= 65 and code <= 90:
		return float(code - 65)
	if code >= 48 and code <= 57:
		return float(26 + code - 48)
	return -1.0


func _active_tank_label() -> String:
	var slot_saves := AppServices.tank_saves()
	if slot_saves == null or not slot_saves.has_method("get_tank_meta"):
		return "Tank"
	var meta: Dictionary = slot_saves.get_tank_meta(int(slot_saves.active_slot))
	var label := String(meta.get("name", "Tank")).strip_edges()
	return label if not label.is_empty() else "Tank"


func _tank_initials(label: String) -> String:
	var upper := label.to_upper()
	var letters := ""
	for part in upper.split(" ", false):
		var word := String(part)
		for i in word.length():
			var ch := word.substr(i, 1)
			if _photo_glyph_index(ch) >= 0.0:
				letters += ch
				break
		if letters.length() >= 2:
			break
	if letters.length() < 2:
		letters = ""
		for i in upper.length():
			var ch2 := upper.substr(i, 1)
			if _photo_glyph_index(ch2) >= 0.0:
				letters += ch2
			if letters.length() >= 2:
				break
	if letters.is_empty():
		return "WL"
	if letters.length() == 1:
		return letters + "L"
	return letters.substr(0, 2)


func _sync_photo_stamps() -> void:
	var cfg := _cfg()
	var look_id := "pixel"
	if cfg != null:
		look_id = _RenderLook.resolve_id(String(cfg.get("render_look")))
	var mat: ShaderMaterial = _finish_materials.get(look_id) as ShaderMaterial
	if mat == null:
		return
	var label := _active_tank_label()
	var initials := _tank_initials(label)
	var seal_on := _photo_framing and look_id == "ink"
	var title_on := _photo_framing and look_id == "woodblock"
	_set_post_uniform(mat, &"stamp_seal", 1.0 if seal_on else 0.0)
	_set_post_uniform(mat, &"seal_a", _photo_glyph_index(initials.substr(0, 1)))
	_set_post_uniform(mat, &"seal_b", _photo_glyph_index(initials.substr(1, 1)))
	var glyphs: PackedFloat32Array = PackedFloat32Array()
	glyphs.resize(8)
	var count := 0
	var upper := label.to_upper()
	for i in upper.length():
		if count >= 8:
			break
		var ch := upper.substr(i, 1)
		if ch == " ":
			glyphs[count] = -1.0
			count += 1
			continue
		var glyph := _photo_glyph_index(ch)
		if glyph < 0.0:
			continue
		glyphs[count] = glyph
		count += 1
	for i in range(count, 8):
		glyphs[i] = -1.0
	_set_post_uniform(mat, &"stamp_title", 1.0 if title_on else 0.0)
	_set_post_uniform(mat, &"title_len", float(count))
	_set_post_uniform(mat, &"title_a", Vector4(glyphs[0], glyphs[1], glyphs[2], glyphs[3]))
	_set_post_uniform(mat, &"title_b", Vector4(glyphs[4], glyphs[5], glyphs[6], glyphs[7]))
	_sync_cyanotype_notes(look_id)


func _pack_stamp_glyphs(text: String) -> PackedFloat32Array:
	var glyphs := PackedFloat32Array()
	glyphs.resize(8)
	var count := 0
	var upper := text.to_upper()
	for i in upper.length():
		if count >= 8:
			break
		var glyph := _photo_glyph_index(upper.substr(i, 1))
		if glyph < 0.0:
			continue
		glyphs[count] = glyph
		count += 1
	for i in range(count, 8):
		glyphs[i] = -1.0
	glyphs.resize(9)
	glyphs[8] = float(count)
	return glyphs


func _tank_litre_text() -> String:
	var cfg := _cfg()
	if cfg == null:
		return "0L"
	var preset := String(cfg.get("vessel_preset"))
	if preset != "" and preset != "custom":
		var printed := TankSpec.volume_label(preset)
		var last := ""
		var run := ""
		for i in printed.length():
			var ch := printed.substr(i, 1)
			if ch >= "0" and ch <= "9":
				run += ch
			elif not run.is_empty():
				last = run
				run = ""
		if not run.is_empty():
			last = run
		if not last.is_empty():
			return last + "L"
	var litres := TankSpec.volume_litres(
		String(cfg.get("tank_shape")),
		float(cfg.get("tank_half_w")),
		float(cfg.get("tank_half_d")),
		float(cfg.get("tank_height")),
		float(cfg.get("water_surface_fraction")))
	return "%dL" % int(round(litres))


func _photo_specimens() -> Array:
	var found: Array = []
	if _sim == null or camera == null or sub_viewport == null:
		return found
	var fish_arr: Variant = _sim.get("fish")
	if not (fish_arr is Array):
		return found
	var ranked: Array = []
	for fish in (fish_arr as Array):
		if not is_instance_valid(fish) or not (fish is Node3D):
			continue
		ranked.append({
			"node": fish,
			"size": float(fish.get("adult_voxel_scale")),
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["size"]) > float(b["size"]))
	var vp := Vector2(sub_viewport.size)
	if vp.x < 1.0 or vp.y < 1.0:
		return found
	for row in ranked:
		if found.size() >= 3:
			break
		var fish: Node3D = row["node"]
		var px: Vector2 = camera.unproject_position(fish.global_position)
		var uv := px / vp
		if uv.x < -0.05 or uv.y < -0.05 or uv.x > 1.05 or uv.y > 1.05:
			continue
		var species := String(fish.get("species")).to_upper()
		var letters := ""
		for i in species.length():
			var ch := species.substr(i, 1)
			if _photo_glyph_index(ch) >= 0.0 and _photo_glyph_index(ch) < 26.0:
				letters += ch
			if letters.length() >= 8:
				break
		if letters.is_empty():
			continue
		found.append({"uv": uv, "text": letters})
	return found


func _sync_cyanotype_notes(look_id: String) -> void:
	var look_mat: ShaderMaterial = _look_materials.get(look_id) as ShaderMaterial
	if look_mat == null:
		return
	var show := _photo_framing and look_id == "cyanotype"
	var stamp_res := Vector2(1280.0, 720.0)
	if is_instance_valid(_post_viewport):
		stamp_res = Vector2(_post_viewport.size)
	_set_post_uniform(look_mat, &"stamp_resolution", stamp_res)
	var litres := _pack_stamp_glyphs(_tank_litre_text() if show and _photo_measure else "")
	_set_post_uniform(look_mat, &"stamp_measure", 1.0 if show and _photo_measure else 0.0)
	_set_post_uniform(look_mat, &"measure_len", litres[8])
	_set_post_uniform(look_mat, &"measure_a", Vector4(litres[0], litres[1], litres[2], litres[3]))
	_set_post_uniform(look_mat, &"measure_b", Vector4(litres[4], litres[5], litres[6], litres[7]))
	var specimens: Array = _photo_specimens() if show and _photo_labels else []
	_set_post_uniform(look_mat, &"stamp_labels", 1.0 if show and _photo_labels else 0.0)
	for n in 3:
		var uv := Vector2(-1.0, -1.0)
		var packed := _pack_stamp_glyphs("")
		if n < specimens.size():
			uv = specimens[n]["uv"]
			packed = _pack_stamp_glyphs(String(specimens[n]["text"]))
		_set_post_uniform(look_mat, StringName("spec_pos%d" % n), uv)
		_set_post_uniform(look_mat, StringName("spec_len%d" % n), packed[8])
		_set_post_uniform(look_mat, StringName("spec%d_a" % n), Vector4(packed[0], packed[1], packed[2], packed[3]))
		_set_post_uniform(look_mat, StringName("spec%d_b" % n), Vector4(packed[4], packed[5], packed[6], packed[7]))


func _advance_look_time() -> void:
	var pinned := OS.get_environment("VISUAL_CAPTURE_LOOK_TIME")
	if not pinned.is_empty():
		_look_time = pinned.to_float()
		return
	var scale := 0.25 if AccessibilityRuntime.reduced_motion_enabled() else 1.0
	if _sim != null and float(_sim.time_scale) <= 0.0:
		scale = 0.0
	_look_time += get_process_delta_time() * scale


func _push_common_look_uniforms(sm: ShaderMaterial, render_w: int, render_h: int) -> void:
	_set_post_uniform(sm, &"internal_resolution", Vector2(float(render_w), float(render_h)))
	_set_post_uniform(sm, &"look_time", _look_time)
	_set_post_uniform(sm, &"motion_scale", AccessibilityRuntime.motion_scale())
	if world != null:
		var world_vis := world.get_node_or_null("AquariumVisuals") as AquariumVisuals
		if world_vis != null:
			_set_post_uniform(sm, &"seasonal_warmth", world_vis.seasonal_palette_shift())


func _push_look_param_uniforms(sm: ShaderMaterial, cfg: Node, look_id: String) -> void:
	var stored: Dictionary = {}
	var all: Variant = cfg.get("render_look_params")
	if all is Dictionary:
		var bag: Variant = (all as Dictionary).get(look_id, {})
		if bag is Dictionary:
			stored = bag
	var finish: ShaderMaterial = _finish_materials.get(look_id) as ShaderMaterial
	for spec_v in _RenderLook.params_of(look_id):
		if not spec_v is Dictionary:
			continue
		var spec: Dictionary = spec_v
		var key := String(spec.get("key", ""))
		if key.is_empty():
			continue
		var value := float(stored.get(key, spec.get("default", 0.0)))
		_set_post_uniform(sm, StringName(key), value)
		if finish != null:
			_set_post_uniform(finish, StringName(key), value)


func _ensure_pigment_field(look_id: String) -> void:
	var pixel_amt := 0.0
	var pigment_cfg_early := _cfg()
	if pigment_cfg_early != null and _RenderLook.resolve_id(look_id) == "pixel":
		pixel_amt = float(pigment_cfg_early.get("pixel_pigment"))
	var want := (_RenderLook.uses_pigment_field(look_id) or pixel_amt > 0.001) and not _multi_view_active()
	if not want:
		if _pigment_field != null and is_instance_valid(_pigment_field):
			if world != null and world.has_method("bind_pigment_field"):
				world.bind_pigment_field(null)
			_pigment_field.queue_free()
		_pigment_field = null
		if _flow_view != null and is_instance_valid(_flow_view):
			_flow_view.queue_free()
		_flow_view = null
		_flow_mat = null
		_set_post_uniform(_quantize_material(), &"pigment_gain", 0.0)
		return
	var pigment_born := _pigment_field == null or not is_instance_valid(_pigment_field)
	if pigment_born:
		_pigment_field = _PigmentFieldScript.new()
		_pigment_field.name = "PigmentField"
		add_child(_pigment_field)
	var pigment_tier := 0
	var pigment_cfg := _cfg()
	if pigment_cfg != null:
		pigment_tier = int(pigment_cfg.get("shader_perf_tier"))
	# Adaptive ladder step 2 and battery saver park the field at tier 2
	# (Node has no .visible — that assignment used to error every frame).
	if _adaptive_shader_cost >= 2 or (pigment_cfg != null and bool(pigment_cfg.get("battery_saver"))):
		pigment_tier = 2
	_pigment_field.call("apply_tier", pigment_tier)
	if world != null and world.has_method("bind_pigment_field"):
		world.bind_pigment_field(_pigment_field)
	if not (_use_flow_cpu or _flow_view != null):
		_flow_view = SubViewport.new()
		_flow_view.name = "FlowScreen"
		_flow_view.size = Vector2i(128, 72)
		_flow_view.transparent_bg = true
		_flow_view.disable_3d = true
		_flow_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flow_mat = ShaderMaterial.new()
		_flow_mat.shader = _FlowScreenShader
		rect.material = _flow_mat
		_flow_view.add_child(rect)
		add_child(_flow_view)
	if pigment_born:
		var warm_tex: Texture2D = null
		if _flow_view != null:
			warm_tex = _flow_view.get_texture()
		_pigment_field.call("prewarm", 1.0, warm_tex)


func _multi_view_active() -> bool:
	if portal_container != null and is_instance_valid(portal_container) and portal_container.visible:
		return true
	return _follow_mode != FollowMode.OFF


func _sync_pigment_views() -> void:
	var cfg := _cfg()
	var look_id := "pixel"
	if cfg != null:
		look_id = _RenderLook.resolve_id(String(cfg.get("render_look")))
	_ensure_pigment_field(look_id)


func _push_flow_camera() -> void:
	if _flow_mat == null or camera == null:
		return
	var cam_xform := camera.get_camera_transform()
	var view := Projection(cam_xform.affine_inverse())
	var proj := camera.get_camera_projection()
	var view_proj := proj * view
	_flow_mat.set_shader_parameter("flow_view_proj", view_proj)
	_flow_mat.set_shader_parameter("flow_inv_view_proj", view_proj.inverse())
	_flow_mat.set_shader_parameter("flow_cam_pos", camera.global_position)
	_flow_mat.set_shader_parameter("flow_ortho",
		camera.projection == Camera3D.PROJECTION_ORTHOGONAL)


func _refresh_flow_cpu() -> void:
	if world == null:
		return
	_flow_cpu_frame += 1
	if _flow_cpu_frame % 4 != 0 and _flow_cpu_tex != null:
		return
	if _flow_cpu_img == null:
		_flow_cpu_img = _FlowScreenCpu.neutral_image(32, 18)
		_flow_cpu_tex = ImageTexture.create_from_image(_flow_cpu_img)
	var half_w := float(world.get("TANK_HALF_W"))
	var half_d := float(world.get("TANK_HALF_D"))
	var height := float(world.get("WATER_HEIGHT"))
	_FlowScreenCpu.fill_box(_flow_cpu_img, Vector3(-half_w, 0.0, -half_d),
		Vector3(half_w * 2.0, height, half_d * 2.0), Callable(world, "sample_flow"))
	_flow_cpu_tex.update(_flow_cpu_img)


func _reset_pigment_on_cut() -> void:
	if _pigment_field == null or not is_instance_valid(_pigment_field):
		return
	var frame := Engine.get_process_frames()
	if frame == _pigment_cut_frame:
		return
	_pigment_cut_frame = frame
	_pigment_field.call("clear")
	var flow_tex: Texture2D = null
	if _use_flow_cpu and _flow_cpu_tex != null:
		flow_tex = _flow_cpu_tex
	elif _flow_view != null and is_instance_valid(_flow_view):
		flow_tex = _flow_view.get_texture()
	_pigment_field.call("prewarm", 1.0, flow_tex)


func _on_photo_angle_jump() -> void:
	if not _photo_framing:
		return
	_reset_pigment_on_cut()


func _pigment_plane_point(_cam: Camera3D) -> Vector3:
	var mid_y := 3.25
	if world != null:
		mid_y = float(world.get("WATER_HEIGHT")) * 0.5
	# Centre slip 0.0058 vs front-third 0.0090 on a sideways pan.
	return Vector3(0.0, mid_y, 0.0)


func _tick_pigment() -> void:
	if _pigment_field == null or not is_instance_valid(_pigment_field):
		return
	var sm := _quantize_material()
	# Tier 2 parks the field (adaptive ladder / battery saver). Stop feeding
	# the look a stub buffer at full gain — that washed watercolor looks wrong.
	if int(_pigment_field.call("tier")) >= 2:
		_set_post_uniform(sm, &"pigment_gain", 0.0)
		return
	var flow_tex: Texture2D = null
	if _use_flow_cpu:
		_refresh_flow_cpu()
		flow_tex = _flow_cpu_tex
	elif _flow_mat != null and _flow_view != null:
		_push_flow_camera()
		flow_tex = _flow_view.get_texture()
	var dt := get_process_delta_time()
	if _sim != null and float(_sim.time_scale) <= 0.0:
		dt = 0.0
	if AccessibilityRuntime.reduced_motion_enabled():
		dt *= 0.25
	if is_instance_valid(sub_viewport):
		_pigment_field.call("note_source", sub_viewport.get_texture())
	if camera != null and is_instance_valid(camera) and world != null:
		var centre := _pigment_plane_point(camera)
		var held := _handheld_now()
		_pigment_field.call("note_camera", camera, centre,
			held.get("pos", Vector3.ZERO), held.get("roll", 0.0), true)
	_pigment_field.call("set_pigment_life", _pigment_life_for_orbit())
	var tannin := 0.0
	if world != null:
		tannin = clampf(float(world.get("tannins")) * 1.2, 0.0, 1.0)
	_pigment_field.call("set_tannin", tannin)
	var bloom := 0.0
	if world != null:
		var column: Variant = world.get("_cached_water_column")
		if column is Dictionary:
			bloom = clampf(float((column as Dictionary).get("bacterial_bloom", 0.0)), 0.0, 1.0)
	_pigment_field.call("set_bacterial_bloom", bloom)
	_pigment_field.call("step", flow_tex, dt)
	_set_post_uniform(sm, &"pigment_tex", _pigment_field.call("texture"))
	_set_post_uniform(sm, &"pigment_gain", 0.85)
	var pixel_amt := 0.0
	var pigment_cfg := _cfg()
	if pigment_cfg != null:
		pixel_amt = float(pigment_cfg.get("pixel_pigment"))
	_set_post_uniform(sm, &"pixel_pigment", pixel_amt)
	var pigment_debug := 0.0
	if OS.get_environment("WALSTAD_PIGMENT_DEBUG") == "1":
		pigment_debug = 1.0
	_set_post_uniform(sm, &"pigment_debug", pigment_debug)
	if flow_tex != null:
		_set_post_uniform(sm, &"flow_tex", flow_tex)
	var saves := AppServices.tank_saves()
	if saves != null:
		_set_post_uniform(sm, &"spatter_seed", float(int(saves.get("active_slot"))) * 19.0 + 3.0)


func push_look_uniform(key: String, value: Variant) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var look_id: String = _RenderLook.resolve_id(String(cfg.get("render_look")))
	var all: Dictionary = {}
	var existing: Variant = cfg.get("render_look_params")
	if existing is Dictionary:
		all = (existing as Dictionary).duplicate(true)
	var bag: Dictionary = {}
	var bag_v: Variant = all.get(look_id, {})
	if bag_v is Dictionary:
		bag = bag_v
	bag[key] = value
	all[look_id] = bag
	cfg.set("render_look_params", all)
	var sm := _quantize_material()
	_set_post_uniform(sm, StringName(key), value)
	var finish: ShaderMaterial = _finish_materials.get(look_id) as ShaderMaterial
	if finish != null:
		_set_post_uniform(finish, StringName(key), value)


func _quantize_material() -> ShaderMaterial:
	if _post_display != null and _post_display.material is ShaderMaterial:
		return _post_display.material as ShaderMaterial
	if display != null and display.material is ShaderMaterial:
		return display.material as ShaderMaterial
	return null


func _ensure_post_pipeline() -> void:
	if is_instance_valid(_post_viewport) and is_instance_valid(_post_display):
		return
	_post_viewport = null
	_post_display = null
	if not is_instance_valid(sub_viewport):
		return
	_post_viewport = SubViewport.new()
	_post_viewport.name = "PostViewport"
	_post_viewport.transparent_bg = true
	_post_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_post_viewport)
	_post_display = TextureRect.new()
	_post_display.name = "PostDisplay"
	_post_display.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_post_display.stretch_mode = TextureRect.STRETCH_SCALE
	_post_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if display.material is ShaderMaterial:
		_post_display.material = display.material
		display.material = null
	_post_viewport.add_child(_post_display)


func _wire_post_textures() -> void:
	if not is_instance_valid(sub_viewport):
		return
	if is_instance_valid(_post_display):
		_post_display.texture = sub_viewport.get_texture()
	if is_instance_valid(_post_viewport) and display != null:
		display.texture = _post_viewport.get_texture()
	elif display != null:
		display.texture = sub_viewport.get_texture()


func _viewport_needs_live_render(aquascape_active: bool) -> bool:
	if aquascape_active:
		return true
	if creature_creator_panel != null and creature_creator_panel.visible:
		return true
	# Keep the tank visible while the guided setup runs (sim paused, player stocking).
	if walkthrough_overlay != null and walkthrough_overlay.visible:
		return true
	return false


func _sync_viewport_update_mode(active: bool) -> void:
	if not is_instance_valid(sub_viewport):
		return
	var live: bool = _viewport_needs_live_render(active)
	var mode := SubViewport.UPDATE_ALWAYS
	if not live and _sim != null and float(_sim.time_scale) <= 0.0:
		mode = SubViewport.UPDATE_DISABLED
	if sub_viewport.render_target_update_mode != mode:
		sub_viewport.render_target_update_mode = mode
	if is_instance_valid(_post_viewport):
		_post_viewport.render_target_update_mode = mode
		_hold_pixel_post_frame()
	if is_instance_valid(_flow_view):
		_flow_view.render_target_update_mode = mode
	if _pigment_field != null and is_instance_valid(_pigment_field):
		for child in _pigment_field.get_children():
			if child is SubViewport:
				(child as SubViewport).render_target_update_mode = mode
	_sync_speed_hud()
	_apply_hud_layout()


func _exit_tree() -> void:
	if _aquascape.mode_changed.is_connected(_sync_viewport_update_mode):
		_aquascape.mode_changed.disconnect(_sync_viewport_update_mode)
	if world != null and world.get("_flow_field") != null:
		world._flow_field.flush()
	if world != null and world.get("_surface_field") != null:
		world._surface_field.flush()
	MindBrainPool.shutdown_join()
	MindBoidsBuffer.reset_for_test()
	MindBoidsCompute.shutdown()
	VoxelMat.shutdown()
	Plant.shutdown_static_caches()
	FloatingPlant.shutdown_static_caches()
	BakedCaustics.reset_for_test()


func _apply_render_config() -> void:
	# Read TankConfig render settings and apply them to the SubViewport,
	# the palette-quantize shader on the Display TextureRect, and the camera.
	var cfg := MainUiRefs.tank_config(self)
	if cfg == null:
		cfg = _cfg()
	if cfg == null:
		return
	var render_w: int = int(cfg.render_width)
	var render_h: int = int(cfg.render_height)
	if _is_mobile():
		var oriented: Vector2i = _oriented_mobile_render_size(render_w, render_h)
		render_w = oriented.x
		render_h = oriented.y
	# Match the live window. A fixed 16:9 buffer on a 16:10 desktop is what
	# left the black bars; expand already grows the root viewport.
	var fitted: Vector2i = RenderResolutionAudit.size_for_window(
		Vector2i(render_w, render_h), get_viewport().get_visible_rect().size)
	render_w = fitted.x
	render_h = fitted.y
	var look_floor: Vector2i = _RenderLook.min_internal_size(String(cfg.get("render_look")))
	if render_w < look_floor.x or render_h < look_floor.y:
		var grow: float = maxf(float(look_floor.x) / float(maxi(render_w, 1)),
			float(look_floor.y) / float(maxi(render_h, 1)))
		render_w = int(ceil(float(render_w) * grow))
		render_h = int(ceil(float(render_h) * grow))
	if not RenderResolutionAudit.post_matches_3d(render_w, render_h, render_w, render_h):
		push_warning("Render post chain must match 3D internal resolution")
	# SubViewport size.
	if is_instance_valid(sub_viewport):
		sub_viewport.size = Vector2i(render_w, render_h)
	if is_instance_valid(_post_viewport):
		_post_viewport.size = Vector2i(render_w, render_h)
		_wire_post_textures()
	# MSAA: 0=disabled, 1=2x, 2=4x, 3=8x (matches Viewport.MSAA enum).
	# Metal + Forward Mobile + MSAA regularly corrupts MultiMesh instance
	# transforms (vertical plant/hardscape spikes). Force Off on macOS.
	var mac: bool = OS.get_name() == "macOS"
	if is_instance_valid(sub_viewport):
		var msaa_v: int = int(cfg.msaa)
		if mac:
			msaa_v = 0
		sub_viewport.msaa_3d = msaa_v as Viewport.MSAA
	# Palette quantize shader uniforms (runs on the internal-res post pass).
	# BEAUTY_2000 #0011: the pass shader comes from the look. Pixel keeps the
	# potato/full choice this block has always made.
	var look_id: String = _RenderLook.resolve_id(String(cfg.get("render_look")))
	PanelTheme.apply_look(look_id, self)
	PanelTheme.apply_contrast(bool(cfg.get("high_contrast")), self)
	_ensure_look_signal(cfg)
	var sm := _quantize_material()
	if sm != null:
		var tier: int = int(cfg.shader_perf_tier)
		# Potato tier strips outline/CRT and caps palette search — on Metal it
		# also reads as "crushed" blacks. Prefer the full quantize path on macOS.
		if mac and tier >= 2 and look_id == "pixel":
			tier = 0
		if (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")) \
				and look_id != "pixel":
			tier = maxi(tier, 1)
		_bind_look_pass(look_id, tier)
		_apply_look_filter(look_id)
		_apply_finish_pass(look_id)
		sm = _quantize_material()
	if sm != null and look_id != "pixel":
		_push_common_look_uniforms(sm, render_w, render_h)
		_push_look_param_uniforms(sm, cfg, look_id)
	elif sm != null:
		var tier: int = int(cfg.shader_perf_tier)
		if mac and tier >= 2:
			tier = 0
		var dither_v: float = float(cfg.dither_strength)
		if render_w <= 256:
			dither_v = maxf(dither_v, 0.90)
		if bool(cfg.get("pixel_purity")):
			dither_v = maxf(dither_v, 0.94)
		sm.set_shader_parameter("dither_strength", dither_v)
		sm.set_shader_parameter("quantize_vibrance", float(cfg.get("quantize_vibrance")))
		sm.set_shader_parameter("quantize_chroma_weight", float(cfg.get("quantize_chroma_weight")))
		sm.set_shader_parameter("bank_soft_penalty", float(cfg.get("bank_soft_penalty")))
		sm.set_shader_parameter("tint_water_keep", float(cfg.get("tint_water_keep")))
		sm.set_shader_parameter("outline_subject_bias", float(cfg.get("outline_subject_bias")))
		_set_post_uniform(sm, &"outline_color_mode", float(cfg.get("outline_color_mode")))
		_set_post_uniform(sm, &"outline_selout", float(cfg.get("outline_selout")))
		_set_post_uniform(sm, &"outline_exterior", float(cfg.get("outline_exterior")))
		_set_post_uniform(sm, &"outline_haze", float(cfg.get("outline_haze")))
		_set_post_uniform(sm, &"glow_outline", float(cfg.get("glow_outline")))
		if _sim != null and _sim.get("day_phase") != null:
			_set_post_uniform(sm, &"day_phase", fposmod(float(_sim.day_phase), 1.0))
		_set_post_uniform(sm, &"plant_outline_strength", float(cfg.get("plant_outline_strength")))
		_set_post_uniform(sm, &"hardscape_outline_strength", float(cfg.get("hardscape_outline_strength")))
		_set_post_uniform(sm, &"outline_px", float(cfg.get("outline_px")))
		_set_post_uniform(sm, &"outline_drop", float(cfg.get("outline_drop")))
		_set_post_uniform(sm, &"outline_debug", float(cfg.get("outline_debug")))
		_set_post_uniform(sm, &"film_grain_size", float(cfg.get("film_grain_size")))
		_set_post_uniform(sm, &"dither_shadows_only", float(cfg.get("dither_shadows_only")))
		_set_post_uniform(sm, &"vignette_letterbox", float(cfg.get("vignette_letterbox")))
		sm.set_shader_parameter("dither_substrate_coarse", float(cfg.get("dither_substrate_coarse")))
		_set_post_uniform(sm, &"dither_pattern", int(cfg.get("dither_pattern")))
		_set_post_uniform(sm, &"dither_pattern_water", int(cfg.get("dither_pattern_water")))
		_set_post_uniform(sm, &"dither_pattern_substrate", int(cfg.get("dither_pattern_substrate")))
		_set_post_uniform(sm, &"dither_pattern_room", int(cfg.get("dither_pattern_room")))
		ShaderUniformLedger.write(sm, &"dither_angle", float(cfg.get("dither_angle")))
		ShaderUniformLedger.write(sm, &"dither_flow", float(cfg.get("dither_flow")))
		ShaderUniformLedger.write(sm, &"dither_animate", float(cfg.get("dither_animate")))
		if _flow_view != null and is_instance_valid(_flow_view):
			_set_post_uniform(sm, &"flow_tex", _flow_view.get_texture())
		_set_post_uniform(sm, &"dither_fauna", float(cfg.get("dither_fauna")))
		_set_post_uniform(sm, &"dither_gradient_only", float(cfg.get("dither_gradient_only")))
		ShaderUniformLedger.write(sm, &"internal_resolution",
			Vector2(float(render_w), float(render_h)))
		ShaderUniformLedger.write(sm, &"region_aware_dither",
			1.0 if cfg.dither_region_aware else 0.0)
		ShaderUniformLedger.write(sm, &"dither_world_lock",
			1.0 if cfg.dither_world_lock else 0.0)
		ShaderUniformLedger.write(sm, &"dither_world_origin",
			Vector2(float(cfg.camera_target_x), float(cfg.camera_target_z)))
		ShaderUniformLedger.write(sm, &"blue_noise_amount", float(cfg.blue_noise_amount))
		ShaderUniformLedger.write(sm, &"room_dither_scale", float(cfg.room_dither_scale))
		var cell_scale: float = clampf(float(render_w) / 384.0, 1.0, 3.0) * clampf(float(cfg.get("dither_cell_user")), 0.5, 3.0)
		sm.set_shader_parameter("dither_cell_scale", cell_scale)
		sm.set_shader_parameter("palette_count_debug",
			1.0 if bool(cfg.get("palette_count_debug")) else 0.0)
		_update_palette_debug_label(bool(cfg.get("palette_count_debug")))
		ShaderUniformLedger.write(sm, &"shader_perf_tier", float(tier))
		ShaderUniformLedger.write(sm, &"palette_bank_lock",
			1.0 if cfg.palette_bank_lock else 0.0)
		ShaderUniformLedger.write(sm, &"palette_lock", float(cfg.get("palette_lock")))
		ShaderUniformLedger.write(sm, &"outline_strength", float(cfg.outline_strength))
		ShaderUniformLedger.write(sm, &"creature_outline_strength",
			_creature_outline_amount(float(cfg.creature_outline_strength)))
		ShaderUniformLedger.write(sm, &"crt_strength", float(cfg.crt_strength))
		ShaderUniformLedger.write(sm, &"selective_glow", float(cfg.selective_glow_strength))
		ShaderUniformLedger.write(sm, &"crt_mode", float(cfg.crt_mode))
		ShaderUniformLedger.write(sm, &"film_grain_strength", float(cfg.film_grain_strength))
		# REAL_TANK_FIDELITY #191–192 — photo-mode rolloff + sensor noise.
		# Gate on handheld/macro/noise only — photo_mode_enhanced defaults true
		# and would otherwise leave noise on for every session.
		var photo_look: bool = bool(cfg.get("photo_handheld")) \
			or bool(cfg.get("photo_macro_mode")) \
			or float(cfg.get("photo_sensor_noise")) > 0.01
		var rolloff: float = float(cfg.get("highlight_rolloff"))
		if photo_look:
			rolloff = maxf(rolloff, 0.65)
		ShaderUniformLedger.write(sm, &"highlight_rolloff", rolloff)
		if photo_look:
			var noise_amt: float = maxf(float(cfg.get("photo_sensor_noise")), 0.18)
			var darkness: float = 0.35
			if _sim != null and _sim.get("day_phase") != null:
				var phase_n: float = fposmod(float(_sim.day_phase), 1.0)
				if phase_n < 0.2 or phase_n > 0.78:
					darkness = 0.9
			sm.set_shader_parameter("sensor_noise", _PhotoLens.noise_for_dark(noise_amt, darkness))
			if look_id == "pixel" and _photo_framing and _PhotoLens.is_wide(_photo_fstop):
				sm.set_shader_parameter("dither_strength", minf(1.0, dither_v + 0.08))
		else:
			sm.set_shader_parameter("sensor_noise", 0.0)
		var fxaa_v: float = float(cfg.get("display_fxaa"))
		var deband_v: float = float(cfg.get("display_deband"))
		if mac and fxaa_v < 0.05:
			fxaa_v = 0.45
		if mac and deband_v < 0.05:
			deband_v = 0.35
		sm.set_shader_parameter("fxaa_strength", fxaa_v)
		sm.set_shader_parameter("deband_strength", deband_v)
		# Hue/sat/warmth already land on materials via VoxelMat globals
		# (iaq_palette_*). Applying them again here double-rotates the frame —
		# reds vanish into greens and the slider "fixes" them weirdly.
		ShaderUniformLedger.write(sm, &"material_hue_shift", 0.0)
		sm.set_shader_parameter("material_saturation", 1.0)
		sm.set_shader_parameter("material_warmth", 0.0)
		sm.set_shader_parameter("material_value", 1.0)
		if world != null:
			var world_vis := world.get_node_or_null("AquariumVisuals") as AquariumVisuals
			if world_vis != null:
				sm.set_shader_parameter("seasonal_warmth", world_vis.seasonal_palette_shift())
		# Per-biotope palette swap: a blackwater tank quantizes through amber
		# tannin colors, a reef through bright alkaline blues, planted through
		# the verdant default. Built at runtime so no extra PNGs are needed.
		_apply_biotope_palette(sm, cfg)
	_ensure_pigment_field(look_id)
	if sm != null:
		_apply_adaptive_shader_cost()
	VoxelMat.set_shader_perf_tier(int(cfg.shader_perf_tier))
	if sm != null and look_id == "pixel":
		var tier: int = int(cfg.shader_perf_tier)
		if tier >= 2:
			sm.set_shader_parameter("outline_strength", 0.0)
			sm.set_shader_parameter("crt_strength", 0.0)
			sm.set_shader_parameter("film_grain_strength", 0.0)
		elif tier >= 1:
			sm.set_shader_parameter("outline_strength", minf(float(cfg.outline_strength), 0.15))
			sm.set_shader_parameter("crt_strength", minf(float(cfg.crt_strength), 0.12))
	_sync_biotope_ui_cohesion(cfg)
	# Integer upscale: lock the display rect to an integer multiple of the
	# SubViewport size, centered, letterboxed with the parent control's
	# background. Off → full-rect anchored display (default).
	_apply_display_layout()
	# Palette bypass (VISUAL_TRUTH_500 #003) is handled in _bind_look_pass()
	# when look_id == "pixel" and cfg.palette_enabled == false.
	# Camera FOV.
	if camera != null:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_current_projection_id = "perspective"
		_sync_camera_fov_for_window()
	# Fog: read from environment if available.
	if world != null:
		var we := world.get_node_or_null("WorldEnvironment")
		if we != null and we.environment != null:
			# Keep volumetric fog off on Metal/macOS — it was a major fence-timeout source.
			we.environment.volumetric_fog_enabled = false
			we.environment.volumetric_fog_density = float(cfg.fog_density)
			we.environment.volumetric_fog_anisotropy = float(cfg.fog_anisotropy)
			we.environment.volumetric_fog_ambient_inject = float(cfg.fog_ambient_inject)
	apply_material_palette()


# 48-color biotope palettes (hex), matching shaders-godot/make_palette.py.
# Built into ImageTextures on demand so each biotope reads in its own color
# story instead of forcing every tank through the planted palette.
const BIOTOPE_PALETTES: Dictionary = {
	# Planted: petrol water, emerald-to-sage foliage, earth and slate,
	# with coral / gold / lapis / plum accents. Mirrors make_palette.py.
	"planted": AestheticsRuntime.PLANTED_PALETTE,
	"blackwater": [
		"0a0704","120c06","241808","3a220e","503016","6a4018","8c5a22","b07838",
		"0c0905","1a130a","2b2014","3d2f1e","57442d","735c40","927758","b29575",
		"0e1a0d","1b2d18","2c4527","4a6738","6c894e","95ad6f","0d1015","1a1d22",
		"2c2f34","444751","5d6068","777a82","92959c","adb0b6","c8cad0","e2e3e7",
		"ffffff","f4e4c8","e0c89a","a13a2a","b86a30","d4a838","2e5a3c","3a4ca0",
		"5e2c80","9c3c70","000000","7d6240","5a4630","3c2f20","241b12","ffffff",
	],
	"hard_alkaline": [
		"0d1f25","1a3947","2e5a6e","467c92","62a1b4","87c2cf","b3def0","dff1f6",
		"2a2620","423d34","5d574b","7c7466","9e957f","c0b899","ddd6b5","f0ecd2",
		"4a4943","6b685d","8b8678","aaa595","c5c0b0","ddd9c8","efeddc","fbfbf0",
		"10301c","1d4a2c","2c6440","458056","6ba07a","94c0a0","ffffff","000000",
		"c44848","d97e2c","e6c92a","2c6db3","3a4ca0","7c2cb0","c44a8e","202020",
		"3a3a3a","5a5a5a","7a7a7a","9a9a9a","bababa","dadada","f0f0f0","ffffff",
	],
	"amazon_clearwater": [
		"081820","122830","1e3f4e","2e5868","428099","5ea3b5","86c4d0","b8e2ea",
		"0a2010","163820","245830","387842","52a058","72c070","a0dc90","d0f0b0",
		"181008","2a1810","3e2818","563820","705030","8c6848","a88868","c8a888",
		"181820","282830","383840","505058","686870","808088","9898a0","b0b0b8",
		"ffffff","e8f4f8","c8e8f0","d84040","e88830","f0d040","289858","4858c8",
		"7828a8","c04888","1a1008","0c0804","000000","584020","f8f4e8","ffffff",
	],
	"tanganyika_rock": [
		"101820","1c2838","2c4050","406878","588ca0","78b0c0","a8d0dc","d8ecf0",
		"201810","382818","503828","685040","887060","a89078","c8b098","e8d8c0",
		"282420","403830","585040","706858","888070","a09880","b8b098","d0c8b0",
		"101418","202428","303438","484c50","606468","787c80","909498","a8acb0",
		"ffffff","f0ece0","d8d0c0","c04038","d87828","e8b830","3878a8","4048a0",
		"682898","984878","000000","584830","2c4a2e","4c7844","f8f4e8","86a860",
	],
	"asian_peat": [
		"080806","100e0a","1a1610","282018","383020","504830","6a6040","887858",
		"0a1008","142010","202818","2c3820","3c5028","507038","689048","88b060",
		"100c08","201810","302818","403828","504838","605848","706858","807868",
		"141210","242220","343230","444240","545250","646260","747270","848280",
		"ffffff","e8dcc8","d0c0a0","983828","b06028","c89830","286840","384898",
		"582878","883868","000000","604820","403018","201008","f0e8d8","ffffff",
	],
	"temperate": [
		"101820","1a2830","283840","385058","507080","6898a8","90b8c8","c0dce8",
		"101810","182818","243828","345038","486848","608860","88a880","b0d0b0",
		"181410","282018","383028","484038","585048","686058","787068","888078",
		"181818","282828","383838","484848","585858","686868","787878","888888",
		"ffffff","e0e8ec","c0d0d8","a83838","c06830","d8a838","387858","4858a0",
		"682880","984870","000000","504838","302820","181410","f0ece4","ffffff",
	],
	"brackish": [
		"101810","1a2818","283828","385038","486848","588058","709870","90b890",
		"181408","282010","383018","484028","585038","686048","787058","888068",
		"141810","202820","2c3830","384840","485850","586860","687870","788880",
		"181818","282820","383830","484840","585850","686860","787870","888880",
		"ffffff","e8ece0","d0d8c8","b04030","c87028","d8a830","387888","404890",
		"602878","904868","000000","585040","403828","282018","f0ece0","ffffff",
	],
	# Neutral 28-31 are pale steel blues (sand and live rock under reef LEDs
	# read blue-white; true greys swallowed the water) and warm 43-45 violet coralline, 46-47 bright aragonite, replacing greys the reef never
	# used: before, sand and rock could only land on the cyan-white
	# highlights and coralline algae had no colour at all (REAL_TANK #10).
	"reef": [
		"061828","0c2840","143860","1c5890","2490b8","40b8d8","68d8f0","a0f0fc",
		"081818","102828","184038","205850","287868","389878","50b898","78d8b8",
		"201008","382010","502818","683820","805028","986838","b08048","c89858",
		"101018","202028","303038","404048","505058","606068","707078","808088",
		"ffffff","f0f8fc","d0e8f0","ff4040","ff8830","ffe040","30c868","4060ff",
		"ff40c0","ff6088","000000","4a2e5e","6e4486","9460b0","e6ded0","d2c7b0",
	],
}
var _biotope_palette_cache: Dictionary = {}


# Pick the palette key for the current tank from its preset/biotope.
func _current_biotope_palette_key(cfg: Node) -> String:
	return AestheticsRuntime.biotope_palette_key(cfg)


# Moonlit variant of a day palette slot. Darken + cool, but keep near-white
# highlights mostly intact so emissive content still burns through.
func _night_palette_color(c: Color) -> Color:
	return AestheticsRuntime.night_palette_color(c)


# Cache identity for a palette build: the biotope plus every setting that
# rewrites its entries. Without the suffix, flipping colorblind mode (or
# duotone) handed back the stale texture for an already-built biotope.
func _palette_variant_key(key: String, cfg: Node) -> String:
	if cfg == null:
		return key
	return "%s|%s|%s|%d|%s|%d" % [
		key,
		String(cfg.get("colorblind_palette")),
		String(cfg.get("duotone_mode")),
		int(cfg.get("duotone_levels")),
		"cool" if bool(cfg.get("cool_shadows")) else "flat",
		int(cfg.get("palette_limit")),
	]


# Build (and cache) day+night ImageTextures for a biotope palette key.
# In duotone mode the biotope hexes are replaced wholesale by a two-color
# ramp, so the texture can be narrower than 48 — callers must push the width
# as `palette_size`.
func _biotope_palette_textures(key: String) -> Array:
	var cfg := _cfg()
	var cache_key := _palette_variant_key(key, cfg)
	if _biotope_palette_cache.has(cache_key):
		return _biotope_palette_cache[cache_key]
	var hexes: Array = []
	if key.begins_with("user:"):
		hexes = AestheticsRuntime.read_hex_palette(key.substr(5))
	elif key.begins_with("built:"):
		hexes = AestheticsRuntime.read_builtin_palette(key.substr(6))
	if hexes.is_empty():
		hexes = BIOTOPE_PALETTES.get(key, BIOTOPE_PALETTES["planted"])
	var cb_mode := "none"
	var duo_mode := "none"
	var duo_levels: int = 6
	if cfg != null:
		cb_mode = String(cfg.get("colorblind_palette"))
		duo_mode = String(cfg.get("duotone_mode"))
		duo_levels = int(cfg.get("duotone_levels"))
	var duo_hexes: Array = AestheticsRuntime.duotone_hexes(duo_mode, duo_levels)
	if not duo_hexes.is_empty():
		# Duotone replaces the palette, so the colorblind remap has nothing
		# left to correct — the ramp is one hue by construction.
		hexes = duo_hexes
	else:
		hexes = AestheticsRuntime.remap_palette_hexes(hexes, cb_mode)
		if cfg != null and bool(cfg.get("cool_shadows")):
			hexes = AestheticsRuntime.cool_shadow_hexes(hexes)
	var limit := 0 if cfg == null else int(cfg.get("palette_limit"))
	if limit == 8 or limit == 16 or limit == 32 or limit == 48:
		hexes = AestheticsRuntime.reduce_ramps(hexes, limit)
	var width: int = clampi(hexes.size(), 1, 48)
	var day_img := Image.create(width, 1, false, Image.FORMAT_RGBA8)
	var night_img := Image.create(width, 1, false, Image.FORMAT_RGBA8)
	if duo_hexes.is_empty():
		for i in range(width):
			var c := Color.from_string("#" + String(hexes[i]), Color.BLACK)
			day_img.set_pixel(i, 0, c)
			night_img.set_pixel(i, 0, _night_palette_color(c))
	else:
		# Night has to stay a straight line between its own endpoints: the
		# shader projects source luma onto that segment, and a per-rung
		# darkening curve would bend the rungs off it.
		var lo := Color.from_string("#" + String(hexes[0]), Color.BLACK)
		var hi := Color.from_string("#" + String(hexes[width - 1]), Color.WHITE)
		var lo_n := _night_palette_color(lo)
		var hi_n := _night_palette_color(hi)
		for i in range(width):
			var t: float = 0.0 if width < 2 else float(i) / float(width - 1)
			day_img.set_pixel(i, 0, lo.lerp(hi, t))
			night_img.set_pixel(i, 0, lo_n.lerp(hi_n, t))
	var day_tex := ImageTexture.create_from_image(day_img)
	var night_tex := ImageTexture.create_from_image(night_img)
	var out: Array = [day_tex, night_tex]
	_biotope_palette_cache[cache_key] = out
	return out


# Assign the biotope's palette textures to the quantize material.
func _apply_biotope_palette(sm: ShaderMaterial, cfg: Node) -> void:
	if sm == null:
		return
	var key := _current_biotope_palette_key(cfg)
	var texs := _biotope_palette_textures(key)
	if texs.size() == 2:
		var day_tex: Texture2D = texs[0]
		var night_tex: Texture2D = texs[1]
		if _palette_cross_key != "" and _palette_cross_key != key \
				and _palette_cross_from != null \
				and not AccessibilityRuntime.reduced_motion_enabled():
			_palette_cross_old = _palette_cross_from
			_palette_cross_left = 0.5
		_palette_cross_from = day_tex
		_palette_cross_key = key
		_palette_night_tex = night_tex
		sm.set_shader_parameter("palette_tex", day_tex)
		if _palette_cross_left > 0.0 and _palette_cross_old != null:
			sm.set_shader_parameter("palette_tex_night", _palette_cross_old)
		else:
			sm.set_shader_parameter("palette_tex_night", night_tex)
		var tex: Texture2D = day_tex
		var palette_n: int = tex.get_width()
		var palette_cap: int = int(cfg.get("palette_limit")) if cfg != null else 0
		if palette_cap > 0:
			palette_n = mini(palette_n, palette_cap)
		ShaderUniformLedger.write(sm, &"palette_size", palette_n)
		var duo: bool = false
		if cfg != null:
			duo = AestheticsRuntime.duotone_active(String(cfg.get("duotone_mode")))
		ShaderUniformLedger.write(sm, &"duotone_amount", 1.0 if duo else 0.0)
	_push_water_cycle()


func _sync_biotope_ui_cohesion(cfg: Node) -> void:
	if cfg == null:
		return
	var key := _current_biotope_palette_key(cfg)
	var hexes: Array = BIOTOPE_PALETTES.get(key, BIOTOPE_PALETTES["planted"])
	hexes = AestheticsRuntime.remap_palette_hexes(hexes, String(cfg.get("colorblind_palette")))
	PanelTheme.sync_biotope_cohesion(hexes)
	if _portal_glass_mat != null:
		_portal_glass_mat.set_shader_parameter("tint", PanelTheme.glass_panel_tint())
	if render_panel != null:
		PanelTheme.apply_panel_chrome(render_panel)


func apply_material_palette() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var water_mat: ShaderMaterial = null
	if world != null and world.get("_water_material_ref") != null:
		var wm: Variant = world.get("_water_material_ref")
		if wm is ShaderMaterial:
			water_mat = wm
	VoxelMat.apply_global_palette(cfg, water_mat)
	# Post quantize must not re-apply the same tint (see _apply_render_config).
	var sm := _quantize_material()
	if sm != null:
		sm.set_shader_parameter("material_hue_shift", 0.0)
		sm.set_shader_parameter("material_saturation", 1.0)
		sm.set_shader_parameter("material_warmth", 0.0)
		sm.set_shader_parameter("material_value", 1.0)


var _water_cycle_t: float = 0.0
var _water_cycle_phase: int = 0
var _water_cycle_live: bool = false


func _water_cycle_on() -> bool:
	var cfg := _cfg()
	return cfg != null and bool(cfg.get("water_palette_cycle")) \
		and not AccessibilityRuntime.reduced_motion_enabled()


func _push_water_cycle() -> void:
	var phase := -1.0
	if _water_cycle_on():
		phase = float(_water_cycle_phase)
	_set_post_uniform(_quantize_material(), &"water_cycle", phase)


func _tick_water_cycle(dt: float) -> void:
	if not _water_cycle_on():
		if _water_cycle_live:
			_water_cycle_live = false
			_water_cycle_phase = 0
			_water_cycle_t = 0.0
			_push_water_cycle()
		return
	_water_cycle_live = true
	_water_cycle_t += dt
	if _water_cycle_t < 0.4:
		return
	_water_cycle_t = 0.0
	_water_cycle_phase = posmod(_water_cycle_phase + 1, 3)
	_push_water_cycle()


var _ghost_tex: ImageTexture = null
var _ghost_tick: float = 0.0
var _last_ghost_mix: float = -1.0
var _palette_cross_key: String = ""
var _palette_cross_from: Texture2D = null
var _palette_cross_old: Texture2D = null
var _palette_night_tex: Texture2D = null
var _palette_cross_left: float = 0.0


func _tick_handheld_ghost(dt: float) -> void:
	var sm := _quantize_material()
	if sm == null or not _mat_has_uniform(sm, "ghost_mix"):
		return
	var cfg := _cfg()
	var on := cfg != null and String(cfg.get("duotone_mode")) == "handheld" \
		and not AccessibilityRuntime.reduced_motion_enabled()
	if not on or _post_viewport == null:
		_ghost_tick = 0.0
		if _last_ghost_mix != 0.0:
			_last_ghost_mix = 0.0
			_set_post_uniform(sm, &"ghost_mix", 0.0)
		return
	_ghost_tick += dt
	if _ghost_tex == null or _ghost_tick >= 0.05:
		_ghost_tick = 0.0
		var src: ViewportTexture = _post_viewport.get_texture()
		if src != null:
			var img: Image = src.get_image()
			if img != null and not img.is_empty():
				if _ghost_tex == null:
					_ghost_tex = ImageTexture.create_from_image(img)
				else:
					_ghost_tex.update(img)
				_set_post_uniform(sm, &"ghost_tex", _ghost_tex)
	var mix_amt := 0.3 if _ghost_tex != null else 0.0
	if _last_ghost_mix != mix_amt:
		_last_ghost_mix = mix_amt
		_set_post_uniform(sm, &"ghost_mix", mix_amt)


func _save_frame_palette() -> void:
	if _post_viewport == null:
		_show_photo_toast("No frame yet")
		return
	var frame_tex: ViewportTexture = _post_viewport.get_texture()
	if frame_tex == null:
		_show_photo_toast("No frame yet")
		return
	var img: Image = frame_tex.get_image()
	var hexes: Array = AestheticsRuntime.median_cut_hexes(img, 16)
	if hexes.is_empty():
		_show_photo_toast("No frame yet")
		return
	var folder := DirAccess.open("user://")
	if folder != null:
		folder.make_dir_recursive("palettes")
	var path := "user://palettes/frame_%d.hex" % int(Time.get_unix_time_from_system())
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		_show_photo_toast("Could not save the palette")
		return
	for hex in hexes:
		out.store_line(String(hex))
	out.close()
	_show_photo_toast("Palette saved")


func _process(dt: float) -> void:
	_tick_water_cycle(dt)
	_tick_handheld_ghost(dt)
	if _photo_step_frames > 0 and _sim != null:
		_photo_step_frames -= 1
		if _photo_step_frames <= 0 and _photo_paused:
			_sim.time_scale = 0.0
	if _photo_framing and _photo_labels:
		var cfg_notes := _cfg()
		var look_now := "pixel"
		if cfg_notes != null:
			look_now = _RenderLook.resolve_id(String(cfg_notes.get("render_look")))
		_sync_cyanotype_notes(look_now)
	_tick_shelf_thumbnail(dt)
	ShaderUniformLedger.tick(dt)
	_aquascape.tick_paint_cooldown(dt)

	# Top-HUD idle-dim. Mirrors MobileHUD: after HUD_IDLE_DIM_SECONDS of no
	# input, fade the top bar so it stops competing with the scene.
	# _notify_hud_input() (called from _input + touch handlers) resets this.
	_hud_idle_seconds += dt
	if _sim != null and _sim.has_method("set_room_idle"):
		_sim.set_room_idle(_hud_idle_seconds)
	var dl_idle: float = SimGate.daylight(_sim, 1.0)
	var screensaver: bool = _hud_idle_seconds > NIGHT_WATCHSCREENSAVER_S and dl_idle < 0.35
	if _sim != null and _sim.has_method("set_screensaver_mode"):
		_sim.set_screensaver_mode(screensaver)
	var hud_dim: Color = Color.WHITE
	if screensaver:
		hud_dim = SCREENSAVER_DIM_MODULATE
	elif _hud_idle_seconds >= IDLE_REVEAL_TIMEOUT_S and _idle_reveal_allowed():
		var reveal_w: float = clampf(
			(_hud_idle_seconds - IDLE_REVEAL_TIMEOUT_S) / IDLE_REVEAL_BLEND_S, 0.0, 1.0)
		hud_dim = HUD_DIM_MODULATE.lerp(IDLE_REVEAL_MODULATE, reveal_w)
	elif _hud_idle_seconds > HUD_IDLE_DIM_SECONDS:
		hud_dim = HUD_DIM_MODULATE
	# Wish #262 — night softens HUD emissives without hiding them.
	if not screensaver and _sim != null and _sim.get("day_phase") != null:
		var phase_n: float = fposmod(float(_sim.day_phase), 1.0)
		var night_w: float = 0.0
		if phase_n >= 0.55 and phase_n < 0.95:
			night_w = 1.0 - absf(phase_n - 0.75) / 0.20
			night_w = clampf(night_w, 0.0, 1.0)
		if night_w > 0.05:
			var night_soft := Color(1.0, 0.94, 0.86, lerpf(1.0, 0.85, night_w))
			hud_dim = Color(hud_dim.r * night_soft.r, hud_dim.g * night_soft.g,
				hud_dim.b * night_soft.b, hud_dim.a * night_soft.a)
	if _minimal_hud_hidden():
		hud_dim.a = 0.0
	if top_hud != null and top_hud.modulate != hud_dim:
		top_hud.modulate = hud_dim
	if right_rail != null and right_rail.modulate != hud_dim:
		right_rail.modulate = hud_dim
	if _rail_flyout != null and _rail_flyout.modulate != hud_dim:
		_rail_flyout.modulate = hud_dim
	if footer_bar != null and footer_bar.modulate != hud_dim:
		footer_bar.modulate = hud_dim
	_sync_cinema_cursor()
	if screensaver and not _moonlight_suggested:
		var cfg_m := _cfg()
		if cfg_m != null and cfg_m.has_method("apply_lighting_preset"):
			cfg_m.apply_lighting_preset("moonlit")
			_moonlight_suggested = true
	if not screensaver:
		_moonlight_suggested = false

	# Time-of-day palette tint. Drives the palette_quantize shader's
	# multiplicative tint so the same 48-color palette breathes between
	# dawn / day / dusk / night without needing 4 distinct PNGs. Cheap:
	# a vec3 set per frame on a single ShaderMaterial.
	_ambient_breath_t += dt
	_update_palette_tod_tint()

	# Frame-time sampling — feeds the render panel's mini-graph + the
	# adaptive quality controller below. Both are no-ops without the
	# corresponding TankConfig toggle, so the cost is just one append.
	_record_frame_time(dt)
	PerfGovernor.record_frame(dt)
	_adaptive_quality_tick(dt)

	_feed_dock_refresh_t += dt
	if _feed_dock_refresh_t >= 2.0:
		_feed_dock_refresh_t = 0.0
		_sync_feed_dock()
		_sync_empty_tank_prompt()
		_sync_care_dock()
	if _care_toast_cooldown_t > 0.0:
		_care_toast_cooldown_t = maxf(0.0, _care_toast_cooldown_t - dt)

	# Periodic autosave. Only ticks the accumulator when we're actually
	# playing (not aquascape-paused, not manually paused) so the 5-minute
	# clock measures user-attention not wall-clock.
	if _sim != null and not _aquascape.is_active and float(_sim.time_scale) > 0.0:
		_autosave_accum += dt
		if _autosave_accum >= AUTOSAVE_INTERVAL_S:
			_autosave_accum = 0.0
			var focused: bool = get_window().has_focus()
			save_active_tank(not focused)
			# PLAYER_WISH #121 — quiet ceremony only when the player is watching.
			if focused:
				_show_status_toast("Saved")

	# Player-glance hook. Push the camera's world position into the sim
	# so bold fish can drift over when the player leans into the glass.
	# Cheap (1 vec assignment + a few clamps + a distance) — runs every
	# frame is fine. The fish.gd side only consults it on its 10 Hz tick.
	if _sim != null and camera != null and _sim.has_method("update_player_glance"):
		var cp: Vector3 = camera.global_position
		var rot_h: float = camera.global_basis.get_euler().length()
		if cp.distance_squared_to(_glance_cam_pos) > 0.0004 \
				or absf(rot_h - _glance_cam_rot_hash) > 0.002:
			_glance_cam_pos = cp
			_glance_cam_rot_hash = rot_h
			_sim.update_player_glance(cp)
	if _sim != null and camera != null and TopdownMotion.is_overhead(self):
		if _shadow_cam_pos == Vector3.INF:
			_shadow_cam_pos = camera.global_position
		var shadow_move: float = camera.global_position.distance_to(_shadow_cam_pos)
		_shadow_cam_pos = camera.global_position
		if shadow_move > 0.55 and _sim.has_method("pulse_shadow"):
			_sim.pulse_shadow(camera.global_position + Vector3(0.0, -1.2, 0.0), clampf(shadow_move * 0.35, 0.5, 1.0))
	
	# ---- Touch: long-press detection (runs every frame while finger is down) ----
	if _touches.size() == 1 and not _long_press_fired:
		var elapsed: float = Time.get_ticks_msec() / 1000.0 - _tap_start_time
		if elapsed >= LONG_PRESS_TIME and _tap_moved < TAP_MAX_MOVE:
			_long_press_fired = true
			# Aquascape mode: pop a radial tool picker centered on the finger.
			# Normal mode: keep the existing auto-orbit toggle. Painting that
			# was started on touch-down gets cancelled so the menu doesn't
			# also drop a voxel.
			if _aquascape.is_active:
				_drag_mode = ""
				_aquascape.end_drag()
				_haptic(22)
				_show_radial_menu(_tap_start_pos)
			else:
				_auto_orbit = AccessibilityRuntime.allow_auto_orbit(not _auto_orbit)
				_haptic(15)
				print_verbose("[walstad_loom] long-press: auto-orbit %s" % ("ON" if _auto_orbit else "OFF"))
	
	# ---- Mouse input (skipped when touch is active to avoid double-fire) ----
	if _is_touch_active():
		# Touch is being handled in _input(); skip mouse polling entirely.
		# Still run keyboard shortcuts, follow-cam, auto-orbit, etc. below.
		pass
	else:
		_process_mouse_input(dt)
	_update_plant_hover_meter()
	_tick_hover_name(dt)
	_sync_tool_cursor()

	# Follow-cam: smoothly track the followed creature. Use the
	# frame-rate-independent lerp formula `1 - exp(-k*dt)` instead of the
	# naive `clampf(dt * k, ...)` so the follow feels equally smooth at 30,
	# 60, or 144 FPS. With the old form, at 30 FPS the lerp weight was 0.1
	# (jumpy), at 144 FPS it was 0.02 (sluggish) — same `k=3` produced
	# very different behavior on different displays.
	if _follow_mode == FollowMode.CINEMATIC and _follow_target != null:
		if not is_instance_valid(_follow_target):
			clear_follow()
		else:
			# Lead the subject by its velocity so the camera anticipates instead
			# of trailing. Free framing lets it roam within a deadzone (less
			# jitter); lock framing keeps it rigidly centered.
			var aim: Vector3 = _follow_target.global_position
			aim = _school_follow_aim(aim)
			# HOLISTIC #024 — slight vertical bias so fry tails stay in frame.
			aim.y += clampf(_follow_subject_height(_follow_target) * 0.12, 0.06, 0.28)
			var vel_v: Variant = _follow_target.get("velocity")
			if vel_v is Vector3:
				# Soften velocity lead when heading lead also applies (#178).
				aim += (vel_v as Vector3) * (FOLLOW_LEAD_TIME * 0.55)
			var head_v: Variant = _follow_target.get("heading")
			if head_v is Vector3:
				aim = CameraController.lead_room_aim(aim, head_v as Vector3,
					_follow_subject_height(_follow_target))
			var hiding: bool = _follow_subject_is_hiding()
			if hiding and _follow_hold_valid:
				aim = _follow_hold_aim
			elif not hiding:
				_follow_hold_aim = aim
				_follow_hold_valid = true
			_tick_follow_occlusion(aim, dt)
			aim += _follow_los_nudge
			if _follow_handoff_s > 0.0:
				_follow_handoff_s = maxf(0.0, _follow_handoff_s - dt)
			var follow_k: float = FOLLOW_LERP_K * (0.45 if _follow_handoff_s > 0.0 else 1.0)
			var t: float = 1.0 - exp(-follow_k * dt)
			if _follow_lock:
				target = target.lerp(aim, t)
				_follow_chasing = false
			else:
				# HOLISTIC #027 — hysteresis so resting fish do not chatter the
				# camera at the deadzone edge.
				# #179: widen the deadzone briefly on dart/startle, then ease catch-up.
				var burst_v: float = float(_follow_target.get("burst_remaining") \
					if _follow_target.get("burst_remaining") != null else 0.0)
				var startle_v: float = float(_follow_target.get("_startle_remaining") \
					if _follow_target.get("_startle_remaining") != null else 0.0)
				var dz: float = MotionStaging.follow_deadzone_for_speed(
					FOLLOW_DEADZONE, burst_v, startle_v)
				var step: Dictionary = CameraController.follow_deadzone_step(
					aim, target, dz, _follow_chasing)
				_follow_chasing = bool(step["chasing"])
				var want: Vector3 = step["target"] as Vector3
				if _follow_chasing:
					# Ease harder while catching a surge so the cam itself sells speed.
					var catch_k: float = FOLLOW_LERP_K * (1.35 if burst_v > 0.1 or startle_v > 0.1 else 1.0)
					t = 1.0 - exp(-catch_k * dt)
					target = target.lerp(want, t)
			# VISUAL_DIRECTIONS #8 + HOLISTIC #024 — size-aware close follow with
			# pullback when a centerpiece would fill the frame at the saved shot.
			var subj_h: float = _follow_subject_height(_follow_target)
			var ceil_r: float = _follow_saved_radius if _follow_saved_radius > 0.0 else radius
			var want_r: float = CameraController.radius_for_subject(
				subj_h,
				float(camera.fov) if camera != null else 45.0,
				ceil_r,
				CameraController.follow_subject_frac(subj_h),
				true)
			var cfg_f := _cfg()
			var span_f: float = 8.0
			if cfg_f != null:
				span_f = maxf(float(cfg_f.get("tank_half_w")),
					float(cfg_f.get("tank_half_d")) * 0.85)
			want_r = maxf(want_r, CameraController.follow_radius_floor(subj_h, span_f))
			radius = lerpf(radius, want_r, 1.0 - exp(-FOLLOW_LERP_K * 0.5 * dt))
			_apply_camera(true)
			
	if _follow_mode != FollowMode.OFF or (_portal_info_panel != null and _portal_info_panel.visible):
		_update_portal_pip()

	_tick_keeper_input(dt)
	_update_follow_reticle(dt)
	_update_attention_halo(dt)
	_tick_follow_inner_thoughts(dt)
	_tick_workspace_inspector(dt)
	_tick_perf_hud(dt)
	_update_follow_dof(dt)
	if _cinema_active:
		_tick_cinema_tour(dt)
	elif not _showreel_presenting and _follow_mode == FollowMode.OFF \
			and _hud_idle_seconds > SCREENSAVER_IDLE_S \
			and _sim != null and _sim.has_method("favorite_creatures") \
			and not _sim.favorite_creatures().is_empty():
		# Idle screensaver: gentle auto-orbit only. Cinematic zoom-follow on
		# idle used to yank framing away from static player control.
		var cfg_idle := _cfg()
		if cfg_idle != null and bool(cfg_idle.idle_cinema_tour):
			set_cycle_scope(CycleScope.FAVORITES)
			set_cinema_mode(true, true)
		elif AccessibilityRuntime.allow_auto_orbit(true):
			_auto_orbit = true
	_tick_showreel(dt)
	_tick_moments(dt)
	_sync_listen_mix()

	_sync_rail_toggles()

	# WASD pan + arrow orbit (desktop only — no keyboard on mobile).
	# Gamepad left stick pans when not in aquascape (aquascape uses LS for reticle).
	if not _is_touch_active() and not _typing_focus_in_ui() and not _intro_dialog_active() \
			and not _has_blocking_modal_overlay():
		var fwd: Vector3 = (target - camera.global_position)
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			fwd = fwd.normalized()
			var right: Vector3 = fwd.cross(Vector3.UP).normalized()
			var step: float = PAN_SPEED * _vessel_speed_scale * dt
			var moved: bool = false
			if Input.is_key_pressed(KEY_W): target += fwd * step; moved = true
			if Input.is_key_pressed(KEY_S): target -= fwd * step; moved = true
			if Input.is_key_pressed(KEY_D): target += right * step; moved = true
			if Input.is_key_pressed(KEY_A): target -= right * step; moved = true
			# Q/E vertical pan yields to aquascape hardscape rotate while building.
			if not _aquascape.is_active:
				if Input.is_key_pressed(KEY_E): target.y += step; moved = true
				if Input.is_key_pressed(KEY_Q): target.y -= step; moved = true
			if Input.is_key_pressed(KEY_F):
				_reset_camera_to_default()
				moved = false  # _reset_camera_to_default already called _apply_camera
			if moved:
				_apply_camera()
		# Arrow keys orbit (Alt+←/→ cycles follow; aquascape selection uses arrows to nudge).
		_process_keyboard_orbit(dt)
		_process_gamepad_camera(dt)

	# Timelapse + dance capture (needs dt from _process).
	if _timelapse_active:
		if _timelapse_until > 0.0 and Time.get_ticks_msec() / 1000.0 >= _timelapse_until:
			_timelapse_until = 0.0
			_toggle_timelapse()
		_timelapse_accum += dt
		if _timelapse_accum >= TIMELAPSE_INTERVAL:
			_timelapse_accum = 0.0
			var frame_path: String = "%s/frame_%05d.png" % [_timelapse_dir, _timelapse_index]
			_timelapse_index += 1
			_request_viewport_image(_save_timelapse_frame.bind(frame_path))
	if _dance_capture_active:
		_dance_capture_accum += dt
		if _dance_capture_accum >= DANCE_CAPTURE_INTERVAL:
			_dance_capture_accum = 0.0
			if _dance_capture_index < DANCE_CAPTURE_FRAMES:
				var dance_path: String = "%s/frame_%05d.png" % [_dance_capture_dir, _dance_capture_index]
				_dance_capture_index += 1
				_request_viewport_image(_save_dance_frame.bind(dance_path))
			else:
				_finish_dance_capture()
	_refresh_state_chip()
	if is_instance_valid(_light_panel) and _light_panel.visible:
		_refresh_light_panel_live()


# Extracted mouse-polling logic. Called from _process() only when touch
# is NOT active (prevents emulated mouse events from fighting touch).
func _process_mouse_input(dt: float) -> void:
	if _intro_dialog_active():
		_orbiting = false
		_suppress_drag_until_release = true
		_hold_escape()
		return
	var mouse_now: Vector2 = get_viewport().get_mouse_position()
	var lmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var mmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
	var rmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var pan_modifier: bool = Input.is_key_pressed(KEY_SHIFT) \
		or Input.is_key_pressed(KEY_SPACE)
	var any_btn: bool = lmb or mmb or rmb
	if not any_btn:
		_suppress_drag_until_release = false

	if any_btn and not _orbiting and not _suppress_drag_until_release:
		if _click_hits_interactive_hud(mouse_now):
			_suppress_drag_until_release = true
			return
		_orbiting = true
		_cam_spin_yaw = 0.0
		_cam_spin_pitch = 0.0
		_cam_zoom_vel = 0.0
		_last_mouse = mouse_now
		_drag_start = mouse_now
		_drag_total = 0.0
		_drag_committed = false
		if mmb:
			_drag_mode = "pan"
			_drag_button = MOUSE_BUTTON_MIDDLE
		elif rmb:
			_drag_button = MOUSE_BUTTON_RIGHT
			_drag_mode = "orbit" if _aquascape.is_active else "dolly"
		else:
			_drag_button = MOUSE_BUTTON_LEFT
			if pan_modifier:
				_drag_mode = "pan"
			elif _aquascape.is_active:
				if _aquascape.begin_gumball_drag(mouse_now):
					_drag_mode = "gumball"
				elif _begin_aquascape_drag(mouse_now):
					_drag_mode = "wood_drag"
				else:
					_drag_mode = "paint"
					_aquascape.begin_stroke()
					_aquascape.place(mouse_now)
			else:
				if is_pond_mode() and Input.is_key_pressed(KEY_ALT):
					_drag_mode = "pond_conduct"
					_pond_conduct_pts.clear()
				else:
					_drag_mode = "orbit"
	elif not any_btn and _orbiting:
		if _drag_mode == "pond_conduct":
			_finish_pond_conduct()
		if _sprinkling:
			_sprinkling = false
			_sprinkle_held = 0.0
		elif _drag_button == MOUSE_BUTTON_LEFT and _drag_mode == "orbit" \
				and _drag_total < DRAG_DEADZONE_PX and not _aquascape.is_active:
			if not _press_skip_feed and not is_pond_mode():
				_drop_food_at_cursor(_drag_start)
			else:
				_try_pick_plant_at(_last_mouse)
		_sprinkle_held = 0.0
		_stir_last = Vector3.INF
		_orbiting = false
		_aquascape.end_stroke()
		_aquascape.end_drag()
		_drag_mode = ""
		_drag_button = 0

	if _orbiting:
		if _drag_button == MOUSE_BUTTON_LEFT \
				and _drag_mode != "paint" \
				and _drag_mode != "wood_drag" \
				and _drag_mode != "gumball" \
				and _drag_mode != "pond_conduct" \
				and _drag_mode != "sprinkle" \
				and _drag_mode != "stir":
			_drag_mode = "pan" if pan_modifier else "orbit"
		if _drag_mode == "orbit" and _stir_wants() and _drag_button == MOUSE_BUTTON_LEFT:
			if _open_water_point(mouse_now) != INVALID_HIT:
				_drag_mode = "stir"
		if _drag_mode == "orbit" and _drag_button == MOUSE_BUTTON_LEFT \
				and not _drag_committed and not _aquascape.is_active and not is_pond_mode():
			_sprinkle_held += dt
			if _sprinkle_held > 0.22:
				_drag_mode = "sprinkle"
				_sprinkling = true
				_sprinkle_cd = 0.0
		if _drag_mode == "sprinkle":
			_sprinkle_cd -= dt
			if _sprinkle_cd <= 0.0:
				_sprinkle_cd = 0.16
				_sprinkle_crumb(mouse_now)
		var delta: Vector2 = mouse_now - _last_mouse
		_last_mouse = mouse_now
		_drag_total += delta.length()
		# Deadzone: don't engage orbit/pan/dolly until the cursor has moved
		# at least DRAG_DEADZONE_PX since mousedown. Paint and wood_drag are
		# exempt — those are tool actions, not navigation, and need to fire
		# on the click itself. Once committed, stays committed for the
		# duration of this drag.
		if not _drag_committed and CameraController.drag_committed(_drag_total):
			_drag_committed = true
		var nav_committed: bool = _drag_committed \
				or _drag_mode == "paint" or _drag_mode == "wood_drag" \
				or _drag_mode == "gumball" or _drag_mode == "pond_conduct"
		if delta.length_squared() > 0.0 and nav_committed:
			match _drag_mode:
				"pan":
					_pan_target(delta)
				"dolly":
					var prev_r: float = radius
					radius = CameraController.dolly(radius, delta.y, _dolly_sens())
					if dt > 0.0:
						_cam_zoom_vel = (radius - prev_r) / dt
					_apply_camera()
				"paint":
					if _aquascape.can_paint() and _aquascape.allows_drag_paint():
						_aquascape.place(mouse_now)
						_aquascape.mark_painted()
				"wood_drag":
					_aquascape.drag_hardscape(mouse_now)
				"gumball":
					_aquascape.drag_gumball(mouse_now)
				"stir":
					_stir_step(mouse_now, dt)
				"pond_conduct":
					_pond_conduct_add(_project_to_surface(mouse_now))
				_:
					if is_pond_mode() and _current_projection_id == "top_down_ortho":
						_pan_target(delta)
						_pond_conduct_add(_project_to_surface(mouse_now))
					else:
						var ob: Vector2 = CameraController.orbit(yaw, pitch, delta, _orbit_sens())
						yaw = ob.x
						pitch = ob.y
						_abandon_panel_framing()
						if dt > 0.0:
							_cam_spin_yaw = (-delta.x * _orbit_sens()) / dt * _CAM_SPIN_GAIN
							_cam_spin_pitch = (-delta.y * _orbit_sens()) / dt * _CAM_SPIN_GAIN
						_apply_camera()


	_drain_zoom(dt)

	# Short ease-out after orbit/zoom release (#196). HOLISTIC #027 — damp
	# through CameraController so sub-rest velocities hard-zero (no chatter).
	if not _orbiting and not _auto_orbit:
		var coast_s: float = CameraController.motion_seconds(0.6, AccessibilityRuntime.reduced_motion_enabled())
		var spin_decay: float = exp(-CameraController.orbit_coast_decay(coast_s) * dt)
		var cam_coasted: bool = false
		if absf(_cam_spin_yaw) > 0.0005 or absf(_cam_spin_pitch) > 0.0005:
			yaw += _cam_spin_yaw * dt
			pitch = clampf(pitch + _cam_spin_pitch * dt, MIN_PITCH, MAX_PITCH)
			_cam_spin_yaw = CameraController.damp_orbit_velocity(_cam_spin_yaw, spin_decay)
			_cam_spin_pitch = CameraController.damp_orbit_velocity(_cam_spin_pitch, spin_decay)
			cam_coasted = true
		if _current_projection_id == "perspective" and absf(_cam_zoom_vel) > 0.004:
			radius = clampf(radius + _cam_zoom_vel * dt, MIN_RADIUS, MAX_RADIUS)
			_cam_zoom_vel = CameraController.damp_orbit_velocity(_cam_zoom_vel, spin_decay, 0.004)
			cam_coasted = true
		if cam_coasted:
			_apply_camera()


	# G toggles auto-orbit. (Space used to do this; it's now reserved as the
	# hold-to-pan modifier, matching Photoshop / Figma muscle memory.)
	if not _is_touch_active() and not _typing_focus_in_ui() and not _intro_dialog_active() \
			and not _has_blocking_modal_overlay():
		var g_now: bool = Input.is_key_pressed(KEY_G)
		if g_now and not _auto_orbit_was_pressed:
			_auto_orbit = AccessibilityRuntime.allow_auto_orbit(not _auto_orbit)
		_auto_orbit_was_pressed = g_now
	if _auto_orbit and AccessibilityRuntime.motion_scale() > 0.0:
		var arc: Dictionary = CameraController.auto_orbit_arc(yaw, AUTO_ORBIT_SPEED, dt, _auto_orbit_phase)
		yaw = float(arc["yaw"])
		_auto_orbit_phase = float(arc["phase"])
		_apply_camera()
	elif TopdownMotion.overhead_yaw_spin and _current_projection_id == "top_down_ortho":
		yaw += 0.035 * dt
		_apply_camera()

	# Edge-triggered shortcuts (keyboard only — mobile gets on-screen buttons).
	var shortcuts_live: bool = not _is_touch_active() and not _typing_focus_in_ui() \
			and not _intro_dialog_active() and not _has_blocking_modal_overlay()
	if not shortcuts_live:
		_hold_escape()
	if shortcuts_live:
		if _showreel_presenting:
			_handle_showreel_shortcuts()
		_handle_shortcut(KEY_P, _toggle_pause)
		var hold_now: bool = Input.is_key_pressed(KEY_BACKSLASH)
		if hold_now and not _light_hold_down:
			_begin_light_hold()
		elif not hold_now and _light_hold_down:
			_end_light_hold()
		_light_hold_down = hold_now
		if not _light_hold_down and Time.get_ticks_msec() > _light_player_until \
				and Time.get_ticks_msec() - _light_baseline_ms > 1500:
			_light_before = _capture_light()
			_light_baseline_ms = Time.get_ticks_msec()
		if not _photo_framing:
			_handle_shortcut(KEY_V, _toggle_camera_views_panel)
		# I = Image / photo framing (F12 remains a quick shutter capture).
		_handle_shortcut(KEY_I, _toggle_photo_mode)
		# J, not M: M already toggles Sound (and Shift+M motion debug).
		_handle_shortcut(KEY_J, _toggle_mind_panel)
		_handle_shortcut(KEY_Y, _toggle_milestones_panel)
		if Input.is_key_pressed(KEY_SHIFT):
			_handle_shortcut(KEY_L, _cycle_look)
		else:
			_handle_shortcut(KEY_L, _toggle_chronicle_panel)
		_handle_shortcut(KEY_1, func(): _on_one())
		_handle_shortcut(KEY_2, func(): _on_two())
		_handle_shortcut(KEY_3, func(): _on_three())
		_handle_shortcut(KEY_4, func(): _on_four())
		_handle_shortcut(KEY_5, func(): _on_five())
		_handle_shortcut(KEY_6, func(): _on_six())
		_handle_shortcut(KEY_7, func(): _on_seven())
		_handle_shortcut(KEY_8, func(): _on_eight())
		if _aquascape.is_active:
			_handle_shortcut(KEY_BRACKETLEFT, func():
				if _aquascape.tool == "object":
					_aquascape.adjust_object_scale(-0.1)
				else:
					_aquascape.adjust_brush(-1))
			_handle_shortcut(KEY_BRACKETRIGHT, func():
				if _aquascape.tool == "object":
					_aquascape.adjust_object_scale(0.1)
				else:
					_aquascape.adjust_brush(1))
			var q_down: bool = Input.is_key_pressed(KEY_Q)
			var q_was: bool = _key_was_pressed.get(KEY_Q, false)
			if q_down and not q_was:
				if _aquascape.tool == "object" and not _aquascape.has_selection():
					_aquascape.rotate_object_preview(-15.0 if Input.is_key_pressed(KEY_SHIFT) else -45.0)
				else:
					_aquascape.rotate_selected_hardscape(15.0)
			_key_was_pressed[KEY_Q] = q_down
			var e_down: bool = Input.is_key_pressed(KEY_E)
			var e_was: bool = _key_was_pressed.get(KEY_E, false)
			if e_down and not e_was:
				if _aquascape.tool == "object" and not _aquascape.has_selection():
					_aquascape.rotate_object_preview(15.0 if Input.is_key_pressed(KEY_SHIFT) else 45.0)
				else:
					_aquascape.rotate_selected_hardscape(-15.0)
			_key_was_pressed[KEY_E] = e_down
			if Input.is_key_pressed(KEY_META) or Input.is_key_pressed(KEY_CTRL):
				var c_down: bool = Input.is_key_pressed(KEY_C)
				var c_was: bool = _key_was_pressed.get(KEY_C, false)
				if c_down and not c_was:
					_aquascape.copy_build()
				_key_was_pressed[KEY_C] = c_down
				var v_down: bool = Input.is_key_pressed(KEY_V)
				var v_was: bool = _key_was_pressed.get(KEY_V, false)
				if v_down and not v_was and _aquascape.tool != "paste":
					_aquascape.set_tool("paste")
				_key_was_pressed[KEY_V] = v_down
				var d_down: bool = Input.is_key_pressed(KEY_D)
				var d_was: bool = _key_was_pressed.get(KEY_D, false)
				if d_down and not d_was and _aquascape.has_selection():
					_aquascape.duplicate_selected()
				_key_was_pressed[KEY_D] = d_down
		var m_down: bool = Input.is_key_pressed(KEY_M)
		var m_was: bool = _key_was_pressed.get(KEY_M, false)
		if m_down and not m_was:
			if Input.is_key_pressed(KEY_SHIFT):
				_toggle_motion_debug()
			else:
				_ui_toggle_side(UiPanelManager.SIDE_SOUND)
		_key_was_pressed[KEY_M] = m_down
		_handle_shortcut(KEY_O, func(): _ui_toggle_side(UiPanelManager.SIDE_SETTINGS))
		_handle_shortcut(KEY_R, func():
			if _aquascape.is_active and _aquascape.tool == "object" and Input.is_key_pressed(KEY_SHIFT):
				_aquascape.reset_object_transform()
			else:
				_ui_toggle_side(UiPanelManager.SIDE_RENDER))
		if _aquascape.is_active:
			_handle_shortcut(KEY_9, func(): _aquascape.set_tool("block"))
			_handle_shortcut(KEY_0, func(): _aquascape.set_tool("eraser"))
		else:
			_handle_shortcut(KEY_9, func(): _cycle_feed_subtype(-1))
			_handle_shortcut(KEY_0, func(): _cycle_feed_subtype(1))
		_handle_shortcut(KEY_F12, func():
			if Input.is_key_pressed(KEY_SHIFT):
				_take_signature_shot()
			elif is_pond_mode():
				take_pond_photo()
			else:
				_take_photo())
		if _chip_popup_key != "":
			_handle_shortcut(KEY_ESCAPE, _close_chip_popups)
		else:
			_handle_shortcut(KEY_ESCAPE, _handle_escape_key)
		if _aquascape.is_active and _aquascape.has_selection() \
				and not Input.is_key_pressed(KEY_ALT):
			var step: float = TerrainVoxelGrid.CELL_SIZE
			if Input.is_key_pressed(KEY_SHIFT):
				step *= 4.0
			_handle_shortcut(KEY_UP, func(): _aquascape.nudge_selection(Vector3(0, 0, -step)))
			_handle_shortcut(KEY_DOWN, func(): _aquascape.nudge_selection(Vector3(0, 0, step)))
			_handle_shortcut(KEY_LEFT, func(): _aquascape.nudge_selection(Vector3(-step, 0, 0)))
			_handle_shortcut(KEY_RIGHT, func(): _aquascape.nudge_selection(Vector3(step, 0, 0)))
		# Alt+←/→ cycles follow; bare arrows orbit via _process_keyboard_orbit.
		_handle_alt_arrow_follow()
		_handle_shortcut(KEY_C, _toggle_portal)
		_handle_shortcut(KEY_K, _toggle_residents_panel)
		_handle_shortcut(KEY_APOSTROPHE, follow_primary_favorite)
		_handle_shortcut(KEY_T, _toggle_timelapse)
		_handle_shortcut(KEY_B, _toggle_aquascape)
		_handle_shortcut(KEY_H, _toggle_immersive_mode)
		_handle_shortcut(KEY_HOME, _ease_camera_home)
		_handle_shortcut(KEY_F, _reset_camera_to_default)
		_handle_shortcut(KEY_BACKSPACE, func():
			if _aquascape.is_active and _aquascape.has_selection():
				_aquascape.delete_selected()
			else:
				_aquascape_undo())
		_handle_shortcut(KEY_DELETE, func():
			if _aquascape.is_active and _aquascape.has_selection():
				_aquascape.delete_selected()
			else:
				_aquascape_undo())
		if _aquascape.is_active:
			var z_down: bool = Input.is_key_pressed(KEY_Z)
			var z_was: bool = _key_was_pressed.get(KEY_Z, false)
			if z_down and not z_was:
				var mod_z: bool = Input.is_key_pressed(KEY_META) or Input.is_key_pressed(KEY_CTRL)
				if Input.is_key_pressed(KEY_SHIFT):
					_aquascape.redo()
				elif mod_z:
					_aquascape.undo()
			_key_was_pressed[KEY_Z] = z_down

	# Aquascape preview voxel: shown at the substrate projection of the
	# current mouse/touch/reticle position, ONLY when in aquascape mode.
	var cursor_pos: Vector2 = _aim_screen_pos()
	if _aquascape.is_active:
		_aquascape.update_workbench(cursor_pos)
		_process_gamepad_aquascape(dt, cursor_pos)
	_update_gamepad_reticle_visual()


func _update_aquascape_preview(mouse_pos: Vector2) -> void:
	_aquascape.update_workbench(mouse_pos)


func _project_to_surface(mouse_pos: Vector2) -> Vector3:
	if camera == null or world == null:
		return INVALID_HIT
	var sv_pos: Vector2 = _window_mouse_to_viewport(mouse_pos)
	var origin: Vector3 = camera.project_ray_origin(sv_pos)
	var dir: Vector3 = camera.project_ray_normal(sv_pos).normalized()
	var surface_y: float = float(world.get("WATER_HEIGHT")) if world.get("WATER_HEIGHT") != null else 6.5
	if absf(dir.y) < 1e-5:
		return INVALID_HIT
	var t: float = (surface_y - origin.y) / dir.y
	if t < 0.0:
		return INVALID_HIT
	var hit: Vector3 = origin + dir * t
	if not SimGate.is_inside_tank(world, hit.x, hit.z, 0.3):
		return INVALID_HIT
	return hit


const GLASS_TAP_RADIUS: float = 14.0
const GLASS_TAP_RADIUS_SQ: float = GLASS_TAP_RADIUS * GLASS_TAP_RADIUS


func _startle_fish_near_tap(mouse_pos: Vector2) -> void:
	if _sim == null:
		return
	if _click_hits_interactive_hud(mouse_pos):
		return
	var hit: Vector3 = _project_to_surface(mouse_pos)
	if hit == INVALID_HIT:
		return
	if Input.is_key_pressed(KEY_SHIFT) and world != null \
			and world.has_method("wipe_mineral_spots_near"):
		if world.wipe_mineral_spots_near(hit) > 0:
			var wipe_audio := get_node_or_null("AmbientAudio")
			if wipe_audio != null and wipe_audio.has_method("play_wipe_squeak"):
				wipe_audio.play_wipe_squeak(hit)
			return
	if world != null and world.has_method("spawn_glass_tap_ripples"):
		world.spawn_glass_tap_ripples(hit)
	elif world != null and world.has_method("spawn_burst_ripple"):
		world.spawn_burst_ripple(hit, 1.75)
	# Knock and the tick land in this same call, before the fish scan,
	# so the glass answers inside one frame.
	_haptic(12, "tap")
	_mark_keeper_moment()
	var tap_audio := get_node_or_null("AmbientAudio")
	if tap_audio != null and tap_audio.has_method("play_glass_tap_sfx"):
		tap_audio.play_glass_tap_sfx(hit)
	if _sim.has_method("pulse_glass_tap"):
		_sim.pulse_glass_tap(hit)
	var nearest_prox: float = 0.0
	for f in _sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var dx0: float = f.position.x - hit.x
		var dz0: float = f.position.z - hit.z
		var d2_0: float = dx0 * dx0 + dz0 * dz0
		if d2_0 > GLASS_TAP_RADIUS_SQ:
			continue
		nearest_prox = maxf(nearest_prox, 1.0 - clampf(sqrt(d2_0) / GLASS_TAP_RADIUS, 0.0, 1.0))
	if _sim.has_method("pulse_startle_bolt"):
		var tap_away: Vector3 = Vector3.ZERO
		var tap_n: int = 0
		for f in _sim.fish:
			if not is_instance_valid(f) or f.get("_dying") == true:
				continue
			var dx0: float = f.position.x - hit.x
			var dz0: float = f.position.z - hit.z
			if dx0 * dx0 + dz0 * dz0 > GLASS_TAP_RADIUS_SQ:
				continue
			var d: Vector3 = Vector3(dx0, 0.0, dz0)
			if d.length_squared() > 0.04:
				tap_away += d.normalized()
				tap_n += 1
		if tap_n > 0:
			tap_away = (tap_away / float(tap_n)).normalized()
		_sim.pulse_startle_bolt(hit, maxf(nearest_prox, 0.15), tap_away)
	for f in _sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var dx: float = f.position.x - hit.x
		var dz: float = f.position.z - hit.z
		var d2_xz: float = dx * dx + dz * dz
		if d2_xz > GLASS_TAP_RADIUS_SQ:
			continue
		var dist: float = sqrt(d2_xz)
		var prox: float = 1.0 - clampf(dist / GLASS_TAP_RADIUS, 0.0, 1.0)
		var away_xz: Vector3 = Vector3(dx, 0.0, dz)
		if away_xz.length_squared() < 1e-4:
			away_xz = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))
		var away: Vector3 = away_xz.normalized()
		var toward: Vector3 = -away
		f._interest_target = hit
		# Inner ring: some fish dart toward the tap (curiosity). Outer: flee.
		var curious: bool = dist < 7.0 and prox > 0.42 and randf() < 0.38
		if curious:
			f.heading_offset = toward * lerpf(0.55, 1.1, prox)
			f._startle_heading = toward
			f._startle_remaining = lerpf(0.22, 0.42, prox)
			f.burst_remaining = maxf(float(f.burst_remaining), lerpf(0.22, 0.38, prox))
		else:
			f.burst_remaining = maxf(float(f.burst_remaining), lerpf(0.38, 0.78, prox))
			f.heading_offset = away * lerpf(0.9, 1.9, prox)
			f._startle_heading = away
			f._startle_remaining = lerpf(0.28, 0.58, prox)
			f.stress = clampf(float(f.stress) + prox * 0.14, 0.0, 1.0)


func _stir_wants() -> bool:
	if _aquascape.is_active:
		return false
	var cfg := _cfg()
	if cfg == null or not bool(cfg.get("stir_with_drag")):
		return false
	if _is_touch_active():
		return true
	var easy: bool = cfg != null and bool(cfg.get("stir_easy"))
	return easy or Input.is_key_pressed(KEY_CTRL)


func _open_water_point(mouse_pos: Vector2) -> Vector3:
	var hit: Vector3 = _project_to_surface(mouse_pos)
	if hit == INVALID_HIT:
		return INVALID_HIT
	var hw: float = 4.0
	var hd: float = 2.5
	var cfg := _cfg()
	if cfg != null:
		hw = maxf(float(cfg.get("tank_half_w")), 0.5)
		hd = maxf(float(cfg.get("tank_half_d")), 0.5)
	if absf(hit.x) > hw * 0.82 or absf(hit.z) > hd * 0.82:
		return INVALID_HIT
	if world != null and world.get("WATER_HEIGHT") != null:
		hit.y = float(world.WATER_HEIGHT) * 0.5
	return hit


func _stir_step(mouse_pos: Vector2, dt: float) -> void:
	var at: Vector3 = _open_water_point(mouse_pos)
	if at == INVALID_HIT:
		_stir_last = Vector3.INF
		return
	var vel: Vector3 = Vector3.ZERO
	if _stir_last != Vector3.INF:
		vel = TankFlowField.stir_velocity(at - _stir_last, maxf(dt, 0.001))
	_stir_last = at
	if vel.length_squared() < 0.002:
		return
	if world != null and world.has_method("deposit_wake"):
		world.deposit_wake(at, vel, TankFlowField.STIR_BODY)
	_stir_ripple_cd = maxf(0.0, _stir_ripple_cd - dt)
	if _stir_ripple_cd <= 0.0 and world != null and world.has_method("spawn_burst_ripple"):
		_stir_ripple_cd = 0.08
		var ripple: Vector3 = at
		if world.get("WATER_HEIGHT") != null:
			ripple.y = float(world.WATER_HEIGHT) - 0.02
		world.spawn_burst_ripple(ripple, clampf(vel.length() / TankFlowField.STIR_SPEED_CAP, 0.2, 0.85))
	var look_cfg := _cfg()
	if look_cfg != null and String(look_cfg.get("render_look")) == "watercolor" \
			and world != null and world.has_method("stamp_pigment"):
		world.stamp_pigment(at, 0.32, Color(0.86, 0.91, 0.95), -0.08)
	var swish := get_node_or_null("AmbientAudio")
	if swish != null and swish.has_method("play_swish"):
		swish.play_swish(vel.length(), at)
	_stir_fish(at, vel)


func _stir_fish(at: Vector3, vel: Vector3) -> void:
	if _sim == null:
		return
	var fast: bool = vel.length() > 1.7
	for f in _sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var away: Vector3 = f.position - at
		away.y = 0.0
		var dist: float = away.length()
		if dist > 2.2 or dist < 0.04:
			continue
		var push: Vector3 = away / dist
		if fast and dist < 0.85:
			f.burst_remaining = maxf(float(f.burst_remaining), 0.32)
			f.heading_offset = push * 0.85
			f._startle_heading = push
			f._startle_remaining = 0.22
		else:
			f.heading_offset = push * 0.22


func _sprinkle_crumb(mouse_pos: Vector2) -> void:
	if _sim == null or _click_hits_interactive_hud(mouse_pos):
		return
	var hit: Vector3 = _project_to_surface(mouse_pos)
	if hit == INVALID_HIT:
		return
	if world != null and world.get("WATER_HEIGHT") != null:
		hit.y = float(world.WATER_HEIGHT) - 0.025
	if _sim.has_method("spawn_player_food"):
		_sim.spawn_player_food(hit, _feed_subtype)
	else:
		_sim._spawn_waste(hit, 0.28, WasteParticle.KIND_FOOD, _feed_subtype)
	_alert_fish_to_feed(hit, _feed_subtype)
	_mark_keeper_moment()
	if world != null and world.has_method("spawn_burst_ripple"):
		world.spawn_burst_ripple(hit, 0.45)
	_haptic(8, "tick")


func _drop_food_at_cursor(mouse_pos: Vector2) -> bool:
	if _sim == null or _aquascape.is_active:
		return false
	if _mouse_over_portal_card():
		return false
	if display == null or not display.get_global_rect().has_point(mouse_pos):
		_show_feed_toast("Click inside the tank view")
		return false
	if _click_hits_interactive_hud(mouse_pos):
		return false
	var hit: Vector3 = _project_to_surface(mouse_pos)
	if hit == INVALID_HIT:
		_show_feed_toast("Aim at the water inside the tank")
		return false
	_play_feed_vfx(hit)
	var feed_hit: Vector3 = hit
	if world != null and world.get("WATER_HEIGHT") != null:
		feed_hit.y = float(world.WATER_HEIGHT) - 0.025
	if _sim.has_method("spawn_player_food"):
		_sim.spawn_player_food(feed_hit, _feed_subtype)
	else:
		_sim._spawn_waste(feed_hit, 0.45, WasteParticle.KIND_FOOD, _feed_subtype)
	var noticed: int = _alert_fish_to_feed(feed_hit, _feed_subtype)
	var msg: String = "%s dropped" % _feed_toast_label()
	if noticed > 0:
		msg = "%s · %d fish noticed" % [msg, noticed]
	else:
		msg = "%s · watch for ripples" % msg
	_show_feed_toast(msg)
	_pulse_feed_dock()
	_haptic(10, "feed")
	_mark_keeper_moment()
	if _onboarding != null:
		_onboarding.on_first_feed()
	_clear_click_drag_state()
	return true


func _clear_click_drag_state() -> void:
	_orbiting = false
	_drag_mode = ""
	_drag_button = 0
	_drag_total = 0.0
	_drag_committed = false
	_press_skip_feed = false
	_suppress_drag_until_release = false


func _play_feed_vfx(hit: Vector3) -> void:
	if _cinema_active and _sim != null:
		var nearest: Node = null
		var nearest_d: float = INF
		for f in _sim.fish:
			if not is_instance_valid(f):
				continue
			var d: float = f.global_position.distance_squared_to(hit)
			if d < nearest_d:
				nearest_d = d
				nearest = f
		if nearest != null:
			cinema_cut_to_event("feed", nearest)
	if world == null:
		return
	if world.has_method("note_surface_feeding"):
		world.note_surface_feeding()
	var feed_audio := get_node_or_null("AmbientAudio")
	if feed_audio != null and feed_audio.has_method("play_feed_sprinkle"):
		feed_audio.play_feed_sprinkle(hit)
	if world.has_method("spawn_feeding_boil"):
		world.spawn_feeding_boil(hit)
	elif world.has_method("spawn_burst_ripple"):
		world.spawn_burst_ripple(hit, 1.75)
	var pinch := GPUParticles3D.new()
	pinch.amount = 10
	pinch.lifetime = 0.55
	pinch.one_shot = true
	pinch.explosiveness = 1.0
	pinch.position = hit + Vector3(0, 0.35, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, -1.2, 0)
	pinch.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.02
	mesh.height = 0.04
	mesh.radial_segments = 4
	mesh.rings = 1
	var tint := Color8(255, 220, 120)
	match _feed_subtype:
		1:
			tint = Color8(255, 170, 80)
		2:
			tint = Color8(220, 70, 55)
		3:
			tint = Color8(140, 210, 80)
	mesh.material = VoxelMat.make(tint)
	pinch.draw_pass_1 = mesh
	world.add_child(pinch)
	pinch.emitting = true
	get_tree().create_timer(0.7).timeout.connect(pinch.queue_free)


func _set_feed_subtype(subtype: int) -> void:
	_feed_subtype = posmod(subtype, UiIcons.FEED_SUBTYPE_KEYS.size())
	_sync_feed_dock()
	_show_feed_toast("%s — click water to drop" % _feed_toast_label())


func _feed_toast_label() -> String:
	return UiIcons.feed_button_label(UiIcons.feed_subtype_key(_feed_subtype), _is_mobile())


func _cycle_feed_subtype(delta: int) -> void:
	_set_feed_subtype(_feed_subtype + delta)


func _setup_feed_dock() -> void:
	if footer_bar == null:
		return
	var hbox: HBoxContainer = footer_bar.get_node_or_null("Margin/HBox") as HBoxContainer
	if hbox == null:
		return
	hbox.add_theme_constant_override("separation", 14)
	_feed_dock = HBoxContainer.new()
	_feed_dock.name = "FeedDock"
	_feed_dock.add_theme_constant_override("separation", 8)
	_feed_dock.tooltip_text = UiIcons.feed_tooltip("dock")
	var feed_lbl := Label.new()
	feed_lbl.text = tr("Feed")
	feed_lbl.tooltip_text = tr("Pick a food, then click the water to drop it")
	PanelTheme.apply_font(feed_lbl, PanelTheme.FONT_SANS, PanelTheme.SIZE_SMALL)
	feed_lbl.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
	feed_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_dock_lbl = feed_lbl
	_feed_dock.add_child(feed_lbl)
	_feed_dock.add_child(PanelTheme.make_hud_chip_divider())
	_feed_btns.clear()
	var compact: bool = _footer_labels_compact()
	for i in UiIcons.FEED_SUBTYPE_KEYS.size():
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(44, PanelTheme._button_min_height() - 4)
		var food_id: String = UiIcons.FEED_SUBTYPE_KEYS[i]
		UiIcons.apply_feed_button(btn, food_id, i == _feed_subtype, compact)
		var idx: int = i
		btn.pressed.connect(func(): _set_feed_subtype(idx))
		_feed_dock.add_child(btn)
		_feed_btns.append(btn)
	# SpeedDock | divider | FeedDock | Spacer | ControlsHint — keep clusters apart.
	var spacer_idx: int = hbox.get_node("Spacer").get_index()
	var speed_feed_div: Control = PanelTheme.make_hud_chip_divider()
	speed_feed_div.name = "SpeedFeedDivider"
	hbox.add_child(speed_feed_div)
	hbox.move_child(speed_feed_div, spacer_idx)
	hbox.add_child(_feed_dock)
	hbox.move_child(_feed_dock, spacer_idx + 1)
	_sync_feed_dock()


func _sync_feed_dock() -> void:
	if _feed_dock == null:
		return
	var show: bool = not _aquascape.is_active
	_feed_dock.visible = show
	var div: Node = footer_bar.get_node_or_null("Margin/HBox/SpeedFeedDivider") if footer_bar != null else null
	if div is CanvasItem:
		(div as CanvasItem).visible = show
	var compact: bool = _footer_labels_compact()
	for i in _feed_btns.size():
		UiIcons.apply_feed_button(
			_feed_btns[i], UiIcons.FEED_SUBTYPE_KEYS[i], i == _feed_subtype, compact)
	if _feed_dock_lbl != null:
		_feed_dock_lbl.text = _feed_dock_status_text()
		var fed: bool = _feed_dock_lbl.text.begins_with("Fed")
		_feed_dock_lbl.add_theme_color_override(
			"font_color", Color(0.78, 0.94, 0.82) if fed else PanelTheme.SECTION_FG)
	var hungry := _feed_dock_status_text() == "Hungry"
	if hungry and not _feed_dock_was_hungry and show \
			and not AccessibilityRuntime.reduced_motion_enabled():
		_pulse_feed_dock()
	_feed_dock_was_hungry = hungry


# Whether the footer's Feed / Care buttons fall back to two-letter labels.
#
# VISUAL_DIRECTIONS #18. This was hardcoded `true` at both call sites, so the
# primary verbs of the game always rendered as `Fl` `Pt` `Wm` `Wf` / `H2O`
# `Fil` — unglossed abbreviations for Flakes, Pellets, Worm, Wafer, Water,
# Filter. UiIcons already carried the readable `name` for each and a comment
# saying buttons "always show a readable name"; the short path was simply the
# only one ever taken.
#
# Compact is now what it claims to be: a response to not having room. The
# breakpoint is the one hud_layout.gd already defines for the top bar, so the
# footer and the stats bar agree about when the window is narrow.
func _footer_labels_compact() -> bool:
	if _is_mobile():
		return true
	if _hud_layout != "":
		return _hud_layout == "compact"
	var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1536, 864)
	return HudLayout.layout_for(vp.x, _is_touch_active()) == "compact"


func _feed_dock_status_text() -> String:
	if _sim != null and _sim.has_method("tank_feed_satiety_ok") \
			and bool(_sim.tank_feed_satiety_ok()):
		return "Fed"
	if _sim != null and _sim.has_method("tank_avg_hunger"):
		if float(_sim.tank_avg_hunger()) >= 0.62:
			return "Hungry"
	return "Feed"


func _sync_empty_tank_prompt() -> void:
	var bare: bool = _tank_looks_empty()
	if not bare:
		if _empty_tank_prompt != null:
			_empty_tank_prompt.visible = false
		return
	if _empty_tank_prompt == null or not is_instance_valid(_empty_tank_prompt):
		_empty_tank_prompt = Label.new()
		_empty_tank_prompt.name = "EmptyTankPrompt"
		_empty_tank_prompt.text = tr("The sand is bare. Plant something, or let a fish in.")
		_empty_tank_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_empty_tank_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_empty_tank_prompt.custom_minimum_size = Vector2(280, 0)
		_empty_tank_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		PanelTheme.as_serif_italic(_empty_tank_prompt, PanelTheme.SIZE_BODY)
		PanelTheme.paint_fg(_empty_tank_prompt, "dim")
		add_child(_empty_tank_prompt)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_empty_tank_prompt.position = Vector2((vp.x - 320.0) * 0.5, vp.y * 0.72)
	_empty_tank_prompt.visible = not _photo_framing and not _aquascape.is_active


func _tank_looks_empty() -> bool:
	if _sim == null or not _sim.has_method("living_creatures"):
		return false
	if not _sim.living_creatures().is_empty():
		return false
	if world != null and world.get("plants_root") is Node:
		var planted: Node = world.get("plants_root")
		if planted.get_child_count() > 0:
			return false
	return true


func _pulse_feed_dock() -> void:
	if _feed_dock == null:
		return
	var tw := create_tween()
	tw.tween_property(_feed_dock, "modulate", Color(1.35, 1.22, 0.82, 1.0), 0.12)
	tw.tween_property(_feed_dock, "modulate", Color.WHITE, 0.35)


func _sync_feed_dock_visibility() -> void:
	_sync_feed_dock()
	_sync_care_dock()


func _setup_care_dock() -> void:
	# PLAYER_WISH #1 — Water + Filter verbs visible beside Feed, no nudge required.
	if footer_bar == null:
		return
	var hbox: HBoxContainer = footer_bar.get_node_or_null("Margin/HBox") as HBoxContainer
	if hbox == null or _feed_dock == null:
		return
	_care_dock = HBoxContainer.new()
	_care_dock.name = "CareDock"
	_care_dock.add_theme_constant_override("separation", 8)
	_care_dock.tooltip_text = UiIcons.care_tooltip("dock")
	var care_lbl := Label.new()
	care_lbl.text = tr("Care")
	care_lbl.tooltip_text = UiIcons.care_tooltip("dock")
	PanelTheme.apply_font(care_lbl, PanelTheme.FONT_SANS, PanelTheme.SIZE_SMALL)
	care_lbl.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
	care_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_care_dock.add_child(care_lbl)
	_care_dock.add_child(PanelTheme.make_hud_chip_divider())
	_care_water_btn = Button.new()
	_care_water_btn.focus_mode = Control.FOCUS_NONE
	_care_water_btn.custom_minimum_size = Vector2(52, PanelTheme._button_min_height() - 4)
	UiIcons.apply_care_button(_care_water_btn, "water", false, _footer_labels_compact())
	_care_water_btn.pressed.connect(_on_care_water_pressed)
	_care_dock.add_child(_care_water_btn)
	_care_filter_btn = Button.new()
	_care_filter_btn.focus_mode = Control.FOCUS_NONE
	_care_filter_btn.custom_minimum_size = Vector2(52, PanelTheme._button_min_height() - 4)
	UiIcons.apply_care_button(_care_filter_btn, "filter", false, _footer_labels_compact())
	_care_filter_btn.pressed.connect(_on_care_filter_pressed)
	_care_dock.add_child(_care_filter_btn)
	# Speed | div | Feed | div | Care | Spacer | ControlsHint
	var feed_idx: int = _feed_dock.get_index()
	var feed_care_div: Control = PanelTheme.make_hud_chip_divider()
	feed_care_div.name = "FeedCareDivider"
	hbox.add_child(feed_care_div)
	hbox.move_child(feed_care_div, feed_idx + 1)
	hbox.add_child(_care_dock)
	hbox.move_child(_care_dock, feed_idx + 2)
	_sync_care_dock()


func _sync_care_dock() -> void:
	if _care_dock == null:
		return
	var show: bool = not _aquascape.is_active
	_care_dock.visible = show
	var div: Node = footer_bar.get_node_or_null("Margin/HBox/FeedCareDivider") if footer_bar != null else null
	if div is CanvasItem:
		(div as CanvasItem).visible = show
	if _care_water_btn != null:
		UiIcons.apply_care_button(_care_water_btn, "water", false, _footer_labels_compact())
	if _care_filter_btn != null:
		var clogged: bool = false
		if _sim != null and _sim.has_method("get_filter_clog"):
			clogged = float(_sim.get_filter_clog()) >= 0.28
		UiIcons.apply_care_button(_care_filter_btn, "filter", clogged, _footer_labels_compact())
		if clogged:
			_care_filter_btn.tooltip_text = tr("%s — due for a rinse") % UiIcons.care_tooltip("filter")


func _on_care_water_pressed() -> void:
	if _sim == null or not _sim.has_method("do_water_change"):
		return
	if _care_toast_cooldown_t > 0.0:
		return
	_sim.do_water_change(0.25)
	_care_toast_cooldown_t = 1.2
	_pulse_care_dock()
	# …and in the tank, not only on the button (VISUAL_DIRECTIONS #16).
	_play_care_feedback("water_change", 0.7)
	_show_status_toast("Water changed · nitrate eased")
	_push_notification("care", NOTIF_SEVERITY_INFO, "Water change",
		"About a quarter of the water was refreshed.", false)


func _on_care_filter_pressed() -> void:
	if _sim == null or not _sim.has_method("rinse_filter"):
		return
	if _care_toast_cooldown_t > 0.0:
		return
	_sim.rinse_filter()
	_care_toast_cooldown_t = 1.2
	_pulse_care_dock()
	# A rinse puffs trapped detritus off the intake and lifts silt — at the
	# intake, where it happened (VISUAL_DIRECTIONS #16).
	_play_care_feedback("filter_rinse", 0.8, _filter_intake_world_pos())
	_sync_care_dock()
	_show_status_toast("Filter rinsed · flow restored")
	_push_notification("care", NOTIF_SEVERITY_INFO, "Filter rinsed",
		"Flow is back. Most of the good bacteria stayed.", false)


# Hand a care action to the world's feedback driver. One place, so the grammar
# cannot drift between actions (VISUAL_DIRECTIONS #16).
func _play_care_feedback(action: String, magnitude: float,
		origin: Vector3 = Vector3.INF) -> void:
	if world == null or not world.has_method("play_care_feedback"):
		return
	world.call("play_care_feedback", action, magnitude, origin)


# Where the filter intake sits, so a rinse is felt at the equipment rather
# than in the middle of the tank. Falls back to the tank centre.
func _filter_intake_world_pos() -> Vector3:
	if world == null:
		return Vector3.INF
	if _sim != null and _sim.get("filter_intake_pos") != null:
		var intake: Vector3 = _sim.filter_intake_pos
		if intake != Vector3.ZERO:
			return intake
	return Vector3.INF


func _pulse_care_dock() -> void:
	if _care_dock == null:
		return
	var tw := create_tween()
	tw.tween_property(_care_dock, "modulate", Color(0.82, 1.2, 1.35, 1.0), 0.12)
	tw.tween_property(_care_dock, "modulate", Color.WHITE, 0.35)


func _refresh_controls_hint() -> void:
	# PLAYER_WISH #41 — always-on footer legend of the sacred verbs.
	if controls_hint == null:
		return
	if _is_mobile():
		controls_hint.text = tr("drag orbit · pinch zoom · tap water to feed · Care in footer · tap creature to select · photo")
	else:
		controls_hint.text = tr("orbit · Feed · Care · click creature to select · F12 photo · H hides HUD · ? help")


func _alert_fish_to_feed(hit: Vector3, food_subtype: int) -> int:
	if _sim == null:
		return 0
	if _sim.has_method("get") and _sim.get("fish") != null:
		const _MF = preload("res://scripts/motion_field.gd")
		_MF.inject_feeding(_sim.fish, hit, 0.72)
		if world != null:
			_MF.deposit_feeding_burst(world, hit, 0.22)
	var noticed: int = 0
	var radius_sq: float = 196.0 if food_subtype == WasteParticle.FOOD_SUB_WORM else 81.0
	for f in _sim.fish:
		if not is_instance_valid(f) or f.get("_dying") == true:
			continue
		var d2: float = f.position.distance_squared_to(hit)
		if d2 > radius_sq:
			continue
		var to_food: Vector3 = hit - f.position
		if to_food.length_squared() < 1e-4:
			continue
		to_food = to_food.normalized()
		f.heading_offset = to_food * lerpf(0.5, 1.2, 1.0 - sqrt(d2 / radius_sq))
		if food_subtype == WasteParticle.FOOD_SUB_WORM:
			f.burst_remaining = maxf(float(f.burst_remaining), 0.55)
			f._startle_heading = to_food
			f._startle_remaining = 0.35
		elif food_subtype == WasteParticle.FOOD_SUB_FLAKE and int(f.mouth_orientation) < 0:
			f.burst_remaining = maxf(float(f.burst_remaining), 0.35)
		noticed += 1
	return noticed


func _maybe_feed_hint() -> void:
	if _feed_hint_shown or _aquascape.is_active or is_pond_mode() or _sim == null:
		return
	_feed_hint_shown = true
	_show_feed_toast("Choose food below · click the water to drop")


func _show_feed_toast(text: String) -> void:
	if _feed_toast_panel == null or not is_instance_valid(_feed_toast_panel):
		_feed_toast_panel = PanelContainer.new()
		_feed_toast_panel.name = "FeedToast"
		_feed_toast_panel.add_theme_stylebox_override("panel", PanelTheme.make_toast_style(Color(0, 0, 0, 0), true))
		_feed_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_feed_toast_panel.z_index = PanelTheme.Z_CENTRE_TOAST
		_feed_toast_panel.anchor_left = 0.5
		_feed_toast_panel.anchor_right = 0.5
		_feed_toast_panel.anchor_top = 1.0
		_feed_toast = Label.new()
		_feed_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		PanelTheme.apply_font(_feed_toast, PanelTheme.FONT_SANS, PanelTheme.SIZE_SMALL)
		_feed_toast.add_theme_color_override("font_color", Color(0.98, 0.96, 0.82))
		_feed_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_left", 2)
		pad.add_theme_constant_override("margin_right", 2)
		pad.add_child(_feed_toast)
		_feed_toast_panel.add_child(pad)
		add_child(_feed_toast_panel)
	_layout_feed_toast()
	if _feed_toast_tween != null and is_instance_valid(_feed_toast_tween):
		_feed_toast_tween.kill()
	_feed_toast.text = text
	_feed_toast_panel.modulate.a = 1.0
	_feed_toast_panel.visible = true
	_layout_feed_toast()
	_feed_toast_tween = create_tween()
	_feed_toast_tween.tween_interval(2.6)
	_feed_toast_tween.tween_property(_feed_toast_panel, "modulate:a", 0.0, 0.6)
	# Faded out = gone: an alpha-0 panel still held the centre slot.
	_feed_toast_tween.tween_callback(func() -> void:
		if _feed_toast_panel != null and is_instance_valid(_feed_toast_panel):
			_feed_toast_panel.visible = false)


func _layout_feed_toast() -> void:
	if _feed_toast_panel == null or not is_instance_valid(_feed_toast_panel):
		return
	_relayout_bottom_centre(_ui_regions()[HudLayout.BOTTOM_CENTRE])


func _fade_in_from_black() -> void:
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.color = _integer_letterbox_color()
	overlay.z_index = 1000
	var thumb: Texture2D = _opening_thumbnail()
	if thumb != null:
		var plate := TextureRect.new()
		plate.set_anchors_preset(Control.PRESET_FULL_RECT)
		plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		plate.texture = thumb
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.z_index = 999
		add_child(plate)
		_opening_plate = plate
	add_child(overlay)
	overlay.modulate.a = 1.0
	_opening_overlay = overlay
	var settling := Label.new()
	settling.text = tr("The water is settling.")
	settling.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	settling.offset_top = -64.0
	settling.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settling.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settling.z_index = 1001
	PanelTheme.as_serif_italic(settling, PanelTheme.SIZE_BODY)
	settling.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
	add_child(settling)
	_opening_hint = settling
	var pull_s: float = _maybe_play_opening_camera()
	await _CaptureReadiness.await_world(
		get_tree(), self, BUILD_SETTLE_CURTAIN_TIMEOUT_S)
	if not is_instance_valid(overlay):
		return
	var reduced: bool = AccessibilityRuntime.reduced_motion_enabled()
	# _finish_opening ends the pull-back, so the fade must outlast it.
	var fade_s: float = 0.4 if reduced else maxf(4.0, pull_s)
	var tw := create_tween()
	_opening_tween = tw
	tw.tween_property(overlay, "modulate:a", 0.0, fade_s) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_finish_opening)


func _opening_thumbnail() -> Texture2D:
	var saves: Node = AppServices.tank_saves()
	if saves == null or not saves.has_method("get_tank_meta"):
		return null
	var meta: Dictionary = saves.get_tank_meta(int(saves.active_slot))
	var path: String = String(meta.get("thumbnail_path", ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var img: Image = Image.load_from_file(path)
	if img == null:
		return null
	return ImageTexture.create_from_image(img)


func _finish_opening() -> void:
	_opening_active = false
	if _opening_overlay != null and is_instance_valid(_opening_overlay):
		_opening_overlay.queue_free()
	if _opening_plate != null and is_instance_valid(_opening_plate):
		_opening_plate.queue_free()
	if _opening_title != null and is_instance_valid(_opening_title):
		_opening_title.queue_free()
	_opening_overlay = null
	_opening_plate = null
	_opening_title = null
	if _opening_hint != null and is_instance_valid(_opening_hint):
		_opening_hint.queue_free()
	_opening_hint = null
	_opening_tween = null
	_opening_settled = true
	if ShowreelTour.is_active():
		call_deferred("_begin_showreel_presentation")
		if _sim != null and _sim.get("fish") is Array and not (_sim.fish as Array).is_empty():
			_boot_had_fish = true
		return
	if _onboarding != null and _onboarding.has_method("maybe_show_whats_new"):
		_onboarding.maybe_show_whats_new()
	if _sim != null and _sim.get("fish") is Array and not (_sim.fish as Array).is_empty():
		_boot_had_fish = true


func _skip_opening() -> void:
	if not _opening_active:
		return
	if _opening_tween != null and _opening_tween.is_valid():
		_opening_tween.kill()
	var hero: Dictionary = _default_camera_for_tank()
	target = hero["target"]
	yaw = float(hero["yaw"])
	pitch = float(hero["pitch"])
	radius = float(hero["radius"])
	_apply_camera()
	_finish_opening()


# Returns how long the pull-back runs, or 0.0 when there is none.
func _maybe_play_opening_camera() -> float:
	var cfg := _cfg()
	if cfg != null and cfg.camera_state_saved:
		_opening_active = false
		return 0.0
	var reduced: bool = AccessibilityRuntime.reduced_motion_enabled()
	var hero: Dictionary = _default_camera_for_tank()
	var end_r: float = clampf(float(hero["radius"]), MIN_RADIUS, MAX_RADIUS)
	var end_target: Vector3 = hero["target"]
	var start_target: Vector3 = _opening_plant_target(end_target)
	var start_r: float = clampf(end_r * 0.34, MIN_RADIUS, end_r)
	target = end_target if reduced else start_target
	yaw = float(hero["yaw"])
	pitch = float(hero["pitch"])
	radius = end_r if reduced else start_r
	_apply_camera()
	_opening_active = not reduced
	if reduced:
		return 0.0
	var first: bool = not FileAccess.file_exists("user://opening_seen.cfg")
	var away: bool = _opening_long_absence()
	var dur: float = 6.0 if first else 4.0
	if first:
		_show_opening_title()
		var seen := ConfigFile.new()
		seen.set_value("app", "seen", true)
		seen.save("user://opening_seen.cfg")
	if away:
		_show_opening_title("Welcome back")
	if _sim != null and _sim.get("day_phase") != null:
		var phase: float = fposmod(float(_sim.day_phase), 1.0)
		if phase < 0.16 and world != null and world.has_method("ramp_opening_lights"):
			world.ramp_opening_lights(dur)
	var tw := create_tween()
	_opening_tween = tw
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(w: float) -> void:
		if not _opening_active:
			return
		radius = lerpf(start_r, end_r, w)
		target = start_target.lerp(end_target, w)
		_apply_camera()
	, 0.0, 1.0, dur)
	if bool(hero.get("section_pan", false)):
		tw.tween_callback(func() -> void:
			AUTO_ORBIT_SPEED = 0.025
			_auto_orbit = true)
	return dur


func _opening_plant_target(fallback: Vector3) -> Vector3:
	if _sim == null or _sim.get("plants") == null:
		return fallback
	var plants: Array = _sim.plants
	if plants.is_empty():
		return fallback
	var plant: Node = plants[0]
	if is_instance_valid(plant) and plant is Node3D:
		return (plant as Node3D).global_position
	return fallback


func _opening_long_absence() -> bool:
	var saves: Node = AppServices.tank_saves()
	if saves == null or not saves.has_method("get_tank_meta"):
		return false
	var meta: Dictionary = saves.get_tank_meta(int(saves.active_slot))
	var opened: int = int(meta.get("last_opened_unix", 0))
	if opened <= 0:
		return false
	return int(Time.get_unix_time_from_system()) - opened > 86400 * 3


func _show_opening_title(text: String = "walstad loom") -> void:
	var title := Label.new()
	title.text = text
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.offset_left = -220.0
	title.offset_right = 220.0
	title.offset_top = -28.0
	title.offset_bottom = 28.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PanelTheme.as_serif(title, PanelTheme.SIZE_SECTION, true)
	title.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.z_index = 80
	add_child(title)
	_opening_title = title


# ---- Time controls + photo mode ----

func _cycle_look() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var ids: Array = _RenderLook.LOOKS.keys()
	if ids.is_empty():
		return
	var current := _RenderLook.resolve_id(String(cfg.get("render_look")))
	var index := ids.find(current)
	var next: String = String(ids[(index + 1) % ids.size()])
	_RenderLook.apply(cfg, next)
	if _notifications_toast_layer != null:
		# Count against the shared toast budget so a look toast + two
		# notification toasts cannot desync `_notification_toast_active`.
		_notification_toast_active += 1
		var look_toast: Toast = ToastStack.present(_notifications_toast_layer, {
			"title": String(_RenderLook.entry(next).get("label", next)),
			"body": "Look",
			"level": Toast.Level.INFO,
		})
		if look_toast == null:
			_notification_toast_active = maxi(0, _notification_toast_active - 1)
		else:
			look_toast.dismissed.connect(func(_x):
				_notification_toast_active = maxi(0, _notification_toast_active - 1)
				_pump_notification_toast_queue())


# For frames where a dialog or text field owns the keyboard. Esc closes those on
# the way down and is still held when the shortcuts come back, so without this
# the same press went on to open "Quit?".
func _hold_escape() -> void:
	_key_was_pressed[KEY_ESCAPE] = Input.is_key_pressed(KEY_ESCAPE)


func _handle_shortcut(key: int, action: Callable) -> void:
	var pressed: bool = Input.is_key_pressed(key) \
			and not Input.is_key_pressed(KEY_META) \
			and not Input.is_key_pressed(KEY_CTRL)
	var was: bool = _key_was_pressed.get(key, false)
	if pressed and not was:
		action.call()
	_key_was_pressed[key] = pressed


# Alt+← / Alt+→ cycle the follow target (bare arrows orbit the camera).
func _handle_alt_arrow_follow() -> void:
	var alt: bool = Input.is_key_pressed(KEY_ALT)
	var left_down: bool = alt and Input.is_key_pressed(KEY_LEFT)
	var right_down: bool = alt and Input.is_key_pressed(KEY_RIGHT)
	if left_down and not bool(_key_was_pressed.get("alt_follow_left", false)):
		cycle_follow(-1)
	if right_down and not bool(_key_was_pressed.get("alt_follow_right", false)):
		cycle_follow(1)
	_key_was_pressed["alt_follow_left"] = left_down
	_key_was_pressed["alt_follow_right"] = right_down


# Continuous arrow-key orbit. Shares CameraController.orbit with mouse drag.
func _process_keyboard_orbit(dt: float) -> void:
	if camera == null:
		return
	if _showreel_presenting:
		return
	if Input.is_key_pressed(KEY_ALT):
		return
	var fo: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if fo != null and (fo is Range or fo is OptionButton or fo is ItemList \
			or fo is TabBar or fo is TabContainer or fo is Tree or fo is ScrollContainer):
		return
	if _aquascape.is_active and _aquascape.has_selection():
		return
	var key_left: bool = Input.is_key_pressed(KEY_LEFT)
	var key_right: bool = Input.is_key_pressed(KEY_RIGHT)
	var key_up: bool = Input.is_key_pressed(KEY_UP)
	var key_down: bool = Input.is_key_pressed(KEY_DOWN)
	var held: bool = key_left or key_right or key_up or key_down
	_key_orbit_gain = CameraController.keyboard_orbit_gain(_key_orbit_gain, held, dt)
	var kbd: Vector2 = CameraController.keyboard_orbit_pixels(
			key_left, key_right, key_up, key_down,
			dt, _vessel_speed_scale) * _key_orbit_gain
	if kbd.length_squared() < 0.000001:
		return
	var ob: Vector2 = CameraController.orbit(yaw, pitch, kbd, _orbit_sens())
	yaw = ob.x
	pitch = ob.y
	_abandon_panel_framing()
	_release_cinematic_follow()
	# Light coast so releasing an arrow doesn't hard-stop.
	if dt > 0.0:
		_cam_spin_yaw = (-kbd.x * _orbit_sens()) / dt * _CAM_SPIN_GAIN * 0.35
		_cam_spin_pitch = (-kbd.y * _orbit_sens()) / dt * _CAM_SPIN_GAIN * 0.35
	_apply_camera()


func _typing_focus_in_ui() -> bool:
	return PanelTheme.typing_focus_in_ui(get_viewport())


func _setup_gamepad() -> void:
	var gp := AppServices.gamepad_input()
	if gp == null:
		return
	if not gp.active_changed.is_connected(_on_gamepad_active_changed):
		gp.active_changed.connect(_on_gamepad_active_changed)
	if not gp.joy_connected.is_connected(_on_gamepad_joy_connected):
		gp.joy_connected.connect(_on_gamepad_joy_connected)
	_ensure_gamepad_reticle()
	_on_gamepad_active_changed(gp.is_gamepad_active())


func _on_gamepad_active_changed(active: bool) -> void:
	PanelTheme.apply_couch_focus_tree(self, active)
	_sync_aquascape_pad_focus()
	if _gamepad_reticle != null:
		_gamepad_reticle.visible = active
	if not active:
		_gamepad_paint_held = false
		if _aquascape.is_active:
			_aquascape.end_stroke()


func _on_gamepad_joy_connected(_device: int, joy_name: String) -> void:
	_show_feed_toast("Controller — Options menu · △ aquascape · ○ back (%s)" % joy_name)


func _ensure_gamepad_reticle() -> void:
	if _gamepad_reticle != null and is_instance_valid(_gamepad_reticle):
		return
	_gamepad_reticle = Control.new()
	_gamepad_reticle.name = "GamepadReticle"
	_gamepad_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gamepad_reticle.z_index = 90
	_gamepad_reticle.visible = false
	add_child(_gamepad_reticle)
	_gamepad_reticle_dot = ColorRect.new()
	_gamepad_reticle_dot.size = Vector2(10, 10)
	_gamepad_reticle_dot.color = Color(0.95, 0.97, 1.0, 0.85)
	_gamepad_reticle_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gamepad_reticle.add_child(_gamepad_reticle_dot)
	var ring := ColorRect.new()
	ring.size = Vector2(22, 22)
	ring.position = Vector2(-6, -6)
	ring.color = Color(0.55, 0.75, 1.0, 0.35)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gamepad_reticle.add_child(ring)
	_gamepad_reticle.move_child(_gamepad_reticle_dot, -1)


func _gamepad() -> Node:
	return AppServices.gamepad_input()


func _aim_screen_pos() -> Vector2:
	if _touches.size() > 0:
		return _touches.values()[0]
	var gp := _gamepad()
	if gp != null and gp.is_gamepad_active():
		return gp.reticle_screen_pos(get_viewport().get_visible_rect().size)
	return get_window().get_mouse_position()


func _gui_blocks_tank_actions() -> bool:
	if _intro_dialog_active():
		return true
	if _typing_focus_in_ui():
		return true
	if _gamepad_menu != null and is_instance_valid(_gamepad_menu):
		return true
	if _onboarding != null and _onboarding.has_method("has_blocking_card") \
			and bool(_onboarding.call("has_blocking_card")):
		return true
	if _onboarding != null and _onboarding.has_method("has_blocking_nudge") \
			and bool(_onboarding.call("has_blocking_nudge")):
		return true
	# Mind/Chronicle/Residents/Camera/Milestones are registered panels —
	# is_any_panel_open() covers them (no per-panel visible patches).
	if _ui_panels != null and _ui_panels.is_any_panel_open():
		return true
	if _cheat_sheet != null and is_instance_valid(_cheat_sheet):
		return true
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == null:
		return false
	# Focused HUD / menu controls should receive Cross as ui_accept, not feed.
	return focus is BaseButton or focus is Slider or focus is LineEdit \
			or focus is TextEdit or focus is ItemList or focus is Tree


func _process_gamepad_camera(dt: float) -> void:
	var gp := _gamepad()
	if gp == null or not gp.is_gamepad_active() or camera == null:
		return
	if _typing_focus_in_ui():
		return
	# Side/modal panels: leave sticks to Godot ui_* focus navigation.
	if not _aquascape.is_active and _gui_blocks_tank_actions():
		return
	# Aquascape: left stick moves reticle; right stick still orbits.
	if _aquascape.is_active:
		gp.update_aquascape_reticle(dt, get_viewport().get_visible_rect().size)
	else:
		var pan_delta: Vector2 = gp.pan_pixel_delta(dt)
		if pan_delta.length_squared() > 0.0:
			_pan_target(pan_delta)
	var look_delta: Vector2 = gp.look_pixel_delta(dt)
	if look_delta.length_squared() > 0.0:
		var ob: Vector2 = CameraController.orbit(yaw, pitch, look_delta, _orbit_sens())
		yaw = ob.x
		pitch = ob.y
		_apply_camera()
	if not _aquascape.is_active:
		var zf: float = gp.zoom_factor_for_dt(dt)
		if absf(zf - 1.0) > 0.0001:
			_zoom_camera_by_factor(zf)
	# R3 hold → reset camera
	if _gamepad_r3_armed and gp.r3_hold_triggered() and not _gamepad_r3_did_hold:
		_gamepad_r3_did_hold = true
		_reset_camera_to_default()


func _process_gamepad_aquascape(_dt: float, cursor_pos: Vector2) -> void:
	var gp := _gamepad()
	if gp == null or not gp.is_gamepad_active():
		return
	if gp.consume_brush_edge("down"):
		_aquascape.adjust_brush(-1)
	if gp.consume_brush_edge("up"):
		_aquascape.adjust_brush(1)
	if _gamepad_paint_held and _aquascape.can_paint() and _aquascape.allows_drag_paint():
		_aquascape.place(cursor_pos)
		_aquascape.mark_painted()


func _update_gamepad_reticle_visual() -> void:
	var gp := _gamepad()
	if _gamepad_reticle == null or gp == null:
		return
	if not gp.is_gamepad_active():
		_gamepad_reticle.visible = false
		return
	_gamepad_reticle.visible = true
	var pos: Vector2 = gp.reticle_screen_pos(get_viewport().get_visible_rect().size)
	_gamepad_reticle.position = pos - Vector2(5, 5)


func _handle_gamepad_action(event: InputEvent) -> bool:
	if event is InputEventKey:
		return false
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		# Allow action presses that originated from joy via is_action_* even on
		# aggregated events — but skip pure keyboard (handled elsewhere).
		if not event.is_action_type():
			return false
	if _typing_focus_in_ui():
		return false
	var gp := _gamepad()
	if gp == null or not gp.has_joypad():
		return false

	# Blocking onboarding cards (away recap, tips) steal Cross / Circle first.
	if _gamepad_menu != null and is_instance_valid(_gamepad_menu):
		if event.is_action_pressed("ui_cancel") \
				or (event is InputEventJoypadButton \
					and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B):
			if event.is_pressed() and not event.is_echo():
				_close_gamepad_menu()
				return true
		# Let focused menu buttons receive Cross via ui_accept.
		if event.is_action_pressed("feed") or event.is_action_pressed("ui_accept") \
				or (event is InputEventJoypadButton \
					and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A):
			return false
		return false
	if _onboarding != null and _onboarding.has_method("has_blocking_card") \
			and bool(_onboarding.call("has_blocking_card")):
		if event.is_action_pressed("feed") or event.is_action_pressed("ui_accept") \
				or event.is_action_pressed("ui_cancel") \
				or (event is InputEventJoypadButton and (
					(event as InputEventJoypadButton).button_index == JOY_BUTTON_A
					or (event as InputEventJoypadButton).button_index == JOY_BUTTON_B)):
			if event.is_pressed() and not event.is_echo():
				_onboarding.call("dismiss_card")
				return true
		return false
	# Soft nudges (O₂ toast, etc.) — Cross activates focused btn / Circle dismisses.
	if _onboarding != null and _onboarding.has_method("has_blocking_nudge") \
			and bool(_onboarding.call("has_blocking_nudge")):
		if event.is_pressed() and not event.is_echo():
			if event.is_action_pressed("ui_cancel") \
					or (event is InputEventJoypadButton \
						and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B):
				_onboarding.call("dismiss_nudge")
				return true
			if event.is_action_pressed("feed") or event.is_action_pressed("ui_accept") \
					or (event is InputEventJoypadButton \
						and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A):
				var focus: Control = get_viewport().gui_get_focus_owner()
				if focus is BaseButton:
					(focus as BaseButton).pressed.emit()
				else:
					_onboarding.call("dismiss_nudge")
				return true
		return false

	# R3 arm / release (photo vs hold-reset).
	if event.is_action_pressed("photo") or event.is_action_pressed("camera_reset"):
		_gamepad_r3_armed = true
		_gamepad_r3_did_hold = false
		return true
	if event.is_action_released("photo") or event.is_action_released("camera_reset"):
		if _gamepad_r3_armed and not _gamepad_r3_did_hold:
			if is_pond_mode():
				take_pond_photo()
			else:
				_take_photo()
		_gamepad_r3_armed = false
		_gamepad_r3_did_hold = false
		return true

	if not event.is_pressed() or event.is_echo():
		if event.is_action_released("feed") and _gamepad_paint_held:
			_gamepad_paint_held = false
			_aquascape.end_stroke()
			return true
		return false

	if event.is_action_pressed("pause"):
		# Options: couch menu hub (Settings / Residents / …). Keyboard P still
		# pauses via _handle_shortcut.
		if _gamepad() != null and _gamepad().is_gamepad_active():
			_toggle_gamepad_menu()
		else:
			_toggle_pause()
		return true
	if event.is_action_pressed("help"):
		_toggle_cheat_sheet()
		return true
	if event.is_action_pressed("settings"):
		_ui_toggle_side(UiPanelManager.SIDE_SETTINGS)
		return true
	# Triangle always toggles aquascape — even when workbench buttons stole focus
	# (that was trapping players in build mode).
	if event.is_action_pressed("aquascape"):
		_gamepad_toggle_aquascape()
		return true
	# Circle in aquascape: clear selection first, then exit build.
	if event.is_action_pressed("ui_cancel") \
			or (event is InputEventJoypadButton \
				and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		if _aquascape.is_active:
			if _aquascape.has_selection():
				_aquascape.clear_selection()
				_show_feed_toast("Selection cleared · ○ again to exit")
			else:
				_gamepad_toggle_aquascape()
			return true

	# When a panel/menu has focus, leave D-pad / Cross to Godot ui_* navigation.
	# Aquascape place/tools still run below when build is active (clear focus).
	if _gui_blocks_tank_actions() and not _aquascape.is_active:
		return false
	if _aquascape.is_active and _gui_blocks_tank_actions():
		# Drop workbench focus so LS/Cross aim & place instead of clicking chips.
		var fo: Control = get_viewport().gui_get_focus_owner()
		if fo != null:
			fo.release_focus()

	# Shoulders: tools in aquascape, Residents / Portal otherwise.
	if event.is_action_pressed("residents") or event.is_action_pressed("tool_prev"):
		if _aquascape.is_active:
			_aquascape.cycle_tool(-1)
		else:
			_toggle_residents_panel()
		return true
	if event.is_action_pressed("portal") or event.is_action_pressed("tool_next"):
		if _aquascape.is_active:
			_aquascape.cycle_tool(1)
		else:
			_toggle_portal()
		return true

	if event.is_action_pressed("follow_prev"):
		if _aquascape.is_active and _aquascape.has_selection():
			_aquascape.nudge_selection(Vector3(-TerrainVoxelGrid.CELL_SIZE, 0, 0))
		else:
			cycle_follow(-1)
		return true
	if event.is_action_pressed("follow_next"):
		if _aquascape.is_active and _aquascape.has_selection():
			_aquascape.nudge_selection(Vector3(TerrainVoxelGrid.CELL_SIZE, 0, 0))
		else:
			cycle_follow(1)
		return true
	if event.is_action_pressed("speed_up"):
		_cycle_sim_speed(1)
		return true
	if event.is_action_pressed("speed_down"):
		_cycle_sim_speed(-1)
		return true

	if event.is_action_pressed("follow_pick"):
		if _aquascape.is_active:
			return false
		var picked: Node3D = _pick_creature_at_click(_aim_screen_pos())
		if picked != null:
			_assign_creature_target(picked)
		return true

	if event.is_action_pressed("feed"):
		var aim: Vector2 = _aim_screen_pos()
		if _aquascape.is_active:
			_aquascape.begin_stroke()
			_aquascape.place(aim)
			_gamepad_paint_held = true
			return true
		_drop_food_at_cursor(aim)
		return true

	return false


func _gamepad_toggle_aquascape() -> void:
	var entering: bool = not _aquascape.is_active
	_toggle_aquascape()
	var gp := _gamepad()
	if gp != null:
		gp.reset_reticle()
	_sync_aquascape_pad_focus()
	if _aquascape.is_active:
		# Don't leave focus trapped on palette chips.
		var fo: Control = get_viewport().gui_get_focus_owner()
		if fo != null:
			fo.release_focus()
		if not _gamepad_aquascape_tip_shown:
			_gamepad_aquascape_tip_shown = true
			_show_feed_toast("LS aim · Cross place · ○ clear/exit · △ exit · Options menu")
		elif gp != null and gp.is_gamepad_active():
			_show_feed_toast("○ or △ to leave Aquascape · Options → Exit")
	elif entering == false:
		_show_feed_toast("Left Aquascape")


func _sync_aquascape_pad_focus() -> void:
	# Couch focus on the workbench palette traps D-pad / Cross on chips and
	# made aquascape feel inescapable. Keep palette mouse-usable but FOCUS_NONE
	# while a pad is driving build mode; restore when leaving.
	var gp := _gamepad()
	var pad_on: bool = gp != null and gp.is_gamepad_active()
	var pad_build: bool = pad_on and _aquascape.is_active
	for root in [aquascape_palette, _aquascape_view_bar]:
		if root == null or not is_instance_valid(root):
			continue
		if pad_build:
			PanelTheme.apply_couch_focus_tree(root, false, true)
		else:
			PanelTheme.apply_couch_focus_tree(root, pad_on)
	if pad_build:
		var fo: Control = get_viewport().gui_get_focus_owner()
		if fo != null and aquascape_palette != null and aquascape_palette.is_ancestor_of(fo):
			fo.release_focus()
		elif fo != null and _aquascape_view_bar != null and _aquascape_view_bar.is_ancestor_of(fo):
			fo.release_focus()


func _cycle_sim_speed(dir: int) -> void:
	if _aquascape.is_active:
		return
	var scales: Array[float] = [1.0, 2.0, 4.0]
	var cur: float = TimeAuthority.base_scale()
	var idx: int = 0
	for i in range(scales.size()):
		if absf(scales[i] - cur) < 0.05:
			idx = i
			break
	idx = clampi(idx + dir, 0, scales.size() - 1)
	_set_time_scale(scales[idx])


func _toggle_gamepad_menu() -> void:
	if _gamepad_menu != null and is_instance_valid(_gamepad_menu):
		_close_gamepad_menu()
		return
	_open_gamepad_menu()


func _close_gamepad_menu() -> bool:
	if _gamepad_menu == null or not is_instance_valid(_gamepad_menu):
		_gamepad_menu = null
		return false
	_gamepad_menu.queue_free()
	_gamepad_menu = null
	_restore_couch_focus_after_gamepad_menu()
	return true


func _restore_couch_focus_after_gamepad_menu() -> void:
	# Options muted the whole HUD while open; put rail/chrome back if pad is live.
	var gp: Node = AppServices.gamepad_input()
	var pad_on: bool = gp != null and gp.has_method("is_gamepad_active") \
			and bool(gp.call("is_gamepad_active"))
	PanelTheme.apply_couch_focus_tree(self, pad_on)


func _open_gamepad_menu() -> void:
	_close_gamepad_menu()
	_prepare_panel_open()
	# Mute HUD/rail so D-pad/Tab cannot leave Options into RightRail chrome.
	PanelTheme.apply_couch_focus_tree(self, false, true)
	var overlay := Control.new()
	overlay.name = "GamepadMenu"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = PanelTheme.Z_HELP
	add_child(overlay)
	_gamepad_menu = overlay
	var scrim := ColorRect.new()
	scrim.color = Color(0, 0, 0, 0.5)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			_close_gamepad_menu())
	overlay.add_child(scrim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -180
	panel.offset_right = 180
	panel.offset_top = -280
	panel.offset_bottom = 280
	PanelTheme.apply_modal_chrome(panel)
	overlay.add_child(panel)
	# House shell: header × pinned above the scrolling destination list.
	var shell: Dictionary = PanelTheme.make_panel_shell("Controller menu", _close_gamepad_menu)
	panel.add_child(shell.root)
	var vb: VBoxContainer = shell.body
	vb.add_theme_constant_override("separation", 6)
	# Order + labels come from ControllerMenu so smoke_controller_coverage.gd
	# can assert Valve's Full Controller Support checklist without a pad.
	var aqua_label: String = ControllerMenu.AQUASCAPE_EXIT if _aquascape.is_active \
			else ControllerMenu.AQUASCAPE_ENTER
	var actions: Dictionary = {
		aqua_label: func(): _close_gamepad_menu(); _gamepad_toggle_aquascape(),
		"Settings": func(): _close_gamepad_menu(); _ui_toggle_side(UiPanelManager.SIDE_SETTINGS),
		"Choose tank": func(): _close_gamepad_menu(); _toggle_vessel_picker(),
		"Residents": func(): _close_gamepad_menu(); _toggle_residents_panel(),
		"Mind": func(): _close_gamepad_menu(); _toggle_mind_panel(),
		"Chronicle": func(): _close_gamepad_menu(); _toggle_chronicle_panel(),
		"Milestones": func(): _close_gamepad_menu(); _toggle_milestones_panel(),
		"Camera views": func(): _close_gamepad_menu(); _toggle_camera_views_panel(),
		"Photo mode": func(): _close_gamepad_menu(); _toggle_photo_mode(),
		"Showreel": func(): _close_gamepad_menu(); _start_showreel_from_tank(),
		"Adopt fish": func(): _close_gamepad_menu(); _ui_toggle_modal(UiPanelManager.MODAL_ADOPT),
		"Library": func(): _close_gamepad_menu(); _ui_toggle_modal(UiPanelManager.MODAL_LIBRARY),
		"Creature Creator": func(): _close_gamepad_menu(); _ui_toggle_modal(UiPanelManager.MODAL_CREATOR),
		"Light": func(): _close_gamepad_menu(); _ui_toggle_side(UiPanelManager.SIDE_LIGHT),
		"Sound": func(): _close_gamepad_menu(); _ui_toggle_side(UiPanelManager.SIDE_SOUND),
		"Rendering": func(): _close_gamepad_menu(); _ui_toggle_side(UiPanelManager.SIDE_RENDER),
		"Copy tank code": func(): _close_gamepad_menu(); copy_share_code(),
		"Help": func(): _close_gamepad_menu(); _toggle_cheat_sheet(),
		"Notifications": func(): _close_gamepad_menu(); _ui_toggle_side(UiPanelManager.SIDE_NOTIFICATIONS),
		"Pause / Resume": func(): _close_gamepad_menu(); _toggle_pause(),
		"Tank list": func(): _close_gamepad_menu(); _on_back_to_menu(),
		"Quit game": func(): _close_gamepad_menu(); _confirm_quit_game(),
		"Close menu": func(): _close_gamepad_menu(),
	}
	var menu_focus: Dictionary = {"first": null, "prev": null}
	var wire_label := func(label: String) -> void:
		var cb: Variant = actions.get(label)
		if cb == null:
			push_error("[walstad_loom] pad menu has no action for '%s'" % label)
			return
		var btn := PanelTheme.make_primary_button(label)
		btn.focus_mode = Control.FOCUS_ALL
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(cb as Callable)
		vb.add_child(btn)
		if menu_focus["first"] == null:
			menu_focus["first"] = btn
		var prev_btn: Button = menu_focus["prev"]
		if prev_btn != null:
			prev_btn.focus_neighbor_bottom = btn.get_path()
			btn.focus_neighbor_top = prev_btn.get_path()
		menu_focus["prev"] = btn
	if _aquascape.is_active:
		wire_label.call(ControllerMenu.AQUASCAPE_EXIT)
	for group in ControllerMenu.destination_groups(_aquascape.is_active):
		var section_labels: Array = group["labels"]
		if section_labels.is_empty():
			continue
		var header := String(group["header"])
		match header:
			ControllerMenu.GROUP_APPEARANCE:
				header = tr("Look")
			ControllerMenu.GROUP_CREATE, ControllerMenu.GROUP_WORLD, \
					ControllerMenu.GROUP_SYSTEM, ControllerMenu.GROUP_ALERTS:
				header = tr(header)
		vb.add_child(PanelTheme.make_section(header))
		for label in section_labels:
			wire_label.call(String(label))
	wire_label.call("Close menu")
	var first_btn: Button = menu_focus["first"]
	var last_btn: Button = menu_focus["prev"]
	# Ring the destination list vertically; seal fills empty L/R so D-pad
	# cannot escape into the HUD rail behind the scrim (QA 15 / JOB-15).
	if first_btn != null and last_btn != null and first_btn != last_btn:
		if first_btn.focus_neighbor_top.is_empty():
			first_btn.focus_neighbor_top = last_btn.get_path()
		if last_btn.focus_neighbor_bottom.is_empty():
			last_btn.focus_neighbor_bottom = first_btn.get_path()
	PanelTheme.seal_focus_scope(overlay)
	if first_btn != null:
		first_btn.call_deferred("grab_focus")


func _is_window_fullscreen() -> bool:
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _toggle_window_fullscreen() -> void:
	if _is_window_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var screen_size: Vector2i = DisplayServer.screen_get_usable_rect().size
		var win_size := Vector2i(mini(1280, maxi(960, screen_size.x - 80)),
				mini(760, maxi(600, screen_size.y - 80)))
		DisplayServer.window_set_size(win_size)
		var usable: Rect2i = DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(usable.position + Vector2i((Vector2(usable.size - win_size) * 0.5).floor()))
		if has_method("push_notification"):
			_push_notification("window_mode", "info", "Windowed mode", "F11 or Alt+Enter for fullscreen", false)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _handle_escape_key() -> void:
	var existing_quit := get_node_or_null("QuitConfirm")
	if existing_quit != null:
		existing_quit.queue_free()
		return
	if _showreel_presenting or ShowreelTour.is_active():
		_exit_showreel()
		return
	if _follow_target != null:
		_clear_follow()
		return
	if _immersive_mode:
		_toggle_immersive_mode()
		return
	if _is_window_fullscreen():
		_toggle_window_fullscreen()
		return
	_confirm_quit_game()


func _confirm_quit_game() -> void:
	var existing := get_node_or_null("QuitConfirm")
	if existing != null:
		existing.queue_free()
		return
	# Pad-reachable quit — required for Full Controller Support (Valve #24083947).
	var root := PanelTheme.make_modal_root(self, PanelTheme.Z_HELP,
			Callable(), PackedStringArray(["Cancel"]))
	var overlay: Control = root["overlay"]
	overlay.name = "QuitConfirm"
	var center: CenterContainer = root["center"]
	var panel := PanelContainer.new()
	PanelTheme.apply_modal_chrome(panel)
	PanelTheme.layout_modal_panel(panel, get_viewport().get_visible_rect().size, 420.0, 330.0, 0.72, 0.62)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var shot: Texture2D = _active_tank_shot()
	if shot != null:
		vb.add_child(PanelTheme.make_shot_preview(shot, 128.0))
	else:
		vb.add_child(PanelTheme.make_living_preview(Color8(140, 200, 170), 2.4, 128.0))
	vb.add_child(PanelTheme.make_title("Quit walstad loom?"))
	vb.add_child(PanelTheme.make_subtitle("This tank autosaves. F11 or Alt+Enter toggles fullscreen."))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var fs_btn := PanelTheme.make_secondary_button("Windowed" if _is_window_fullscreen() else "Fullscreen")
	fs_btn.focus_mode = Control.FOCUS_ALL
	fs_btn.pressed.connect(func():
		_toggle_window_fullscreen()
		fs_btn.text = tr("Windowed") if _is_window_fullscreen() else tr("Fullscreen"))
	row.add_child(fs_btn)
	var cancel := PanelTheme.make_secondary_button("Cancel")
	cancel.focus_mode = Control.FOCUS_ALL
	cancel.pressed.connect(func(): overlay.queue_free())
	row.add_child(cancel)
	var quit_btn := PanelTheme.make_primary_button("Quit")
	quit_btn.focus_mode = Control.FOCUS_ALL
	quit_btn.pressed.connect(func():
		overlay.queue_free()
		_quit_to_desktop())
	row.add_child(quit_btn)
	fs_btn.focus_neighbor_right = cancel.get_path()
	cancel.focus_neighbor_left = fs_btn.get_path()
	cancel.focus_neighbor_right = quit_btn.get_path()
	quit_btn.focus_neighbor_left = cancel.get_path()
	cancel.call_deferred("grab_focus")


func _active_tank_shot() -> Texture2D:
	var saves := AppServices.tank_saves()
	if saves == null or not saves.has_method("thumbnail_path"):
		return null
	var path: String = String(saves.thumbnail_path(int(saves.active_slot)))
	if path == "" or not FileAccess.file_exists(path):
		return null
	var img: Image = preload("res://scripts/tank_thumbnail.gd").load_image(path)
	if img == null:
		return null
	return ImageTexture.create_from_image(img)


func _quit_to_desktop() -> void:
	_persist_last_quit_unix()
	if _save_restored:
		await _save_active_tank_with_thumbnail()
	get_tree().quit()


func _keeper_input_active() -> bool:
	return _keeper_say_edit != null and is_instance_valid(_keeper_say_edit) \
			and _keeper_say_edit.has_focus()


func _prepare_panel_open() -> void:
	_close_rail_flyout()
	_close_chip_popups()


func _close_rail_flyout() -> bool:
	if _rail_flyout != null and _rail_flyout.visible:
		_rail_flyout.visible = false
		return true
	return false


func _close_residents_panel() -> void:
	if _residents_panel == null:
		return
	_residents_panel.visible = false
	if _residents_panel.has_method("_hide_panel"):
		_residents_panel.call("_hide_panel")


func _close_camera_views_panel() -> void:
	if _camera_views_panel == null:
		return
	PanelTheme.transition_panel(_camera_views_panel, false, "right")


# Browse tanks the way you would in a shop. Lazy-built like the other
# panels; see vessel_picker.gd for why this replaced a dropdown.
func _toggle_vessel_picker() -> void:
	if _vessel_picker == null:
		var script := load("res://scripts/vessel_picker.gd")
		_vessel_picker = script.new() as Control
		_vessel_picker.name = "VesselPicker"
		_vessel_picker.set("main_ref", self)
		add_child(_vessel_picker)
		if _vessel_picker.has_signal("vessel_chosen"):
			_vessel_picker.connect("vessel_chosen", _on_vessel_chosen)
		_apply_panel_layout()
	if PanelTheme.is_panel_open(_vessel_picker):
		close_vessel_picker()
		return
	_prepare_panel_open()
	# A centred modal like Library / Creator: scrim, side panels closed.
	_ui_panels.close_side_panels()
	if _vessel_picker.has_method("sync_from_config"):
		_vessel_picker.call("sync_from_config")
	_ui_panels.open(UiPanelManager.MODAL_VESSEL)
	PanelTheme.schedule_couch_focus(_vessel_picker,
			PackedStringArray(["Use this tank"]))


func close_vessel_picker() -> void:
	if _vessel_picker == null:
		return
	PanelTheme.transition_panel(_vessel_picker, false, "modal")
	_sync_rail_toggles()


func _on_vessel_chosen(key: String) -> void:
	# The footprint changed, so the world has to be rebuilt around it.
	var lg: Node = AppServices.app_log()
	if lg != null and lg.has_method("info"):
		lg.info("vessel", "rebuilding tank for %s" % key)
	_push_notification("system", NOTIF_SEVERITY_INFO,
			tr("Tank changed"),
			"%s — %s" % [TankSpec.volume_label(key), TankSpec.dimensions_label(key)],
			true)


func close_mind_panel() -> void:
	if _mind_panel == null:
		return
	PanelTheme.transition_panel(_mind_panel, false, "left")
	_sync_rail_toggles()


func close_chronicle_panel() -> void:
	if _chronicle_panel == null:
		return
	PanelTheme.transition_panel(_chronicle_panel, false, "left")
	_sync_rail_toggles()


func _has_blocking_modal_overlay() -> bool:
	if _ui_panels != null and _ui_panels.is_modal_open():
		return true
	for popup_name in ["InfoPopup", "QuitConfirm", "OllamaOnboardingModal"]:
		var popup: Node = get_node_or_null(popup_name)
		if is_instance_valid(popup) and popup is CanvasItem and (popup as CanvasItem).visible:
			return true
	for node in [_gamepad_menu, _tutorial_overlay, walkthrough_overlay, _coachmark_overlay]:
		if is_instance_valid(node) and node is CanvasItem and (node as CanvasItem).visible:
			return true
	return false


func _click_hits_interactive_hud(mouse_pos: Vector2) -> bool:
	if _has_blocking_modal_overlay():
		return true
	var vp: Viewport = get_viewport()
	if vp != null:
		for sub in vp.get_embedded_subwindows():
			if is_instance_valid(sub) and sub.visible:
				var sr := Rect2(Vector2(sub.position), Vector2(sub.size))
				if sr.has_point(mouse_pos):
					return true
	if DisplayServer.window_get_active_popup() != DisplayServer.INVALID_WINDOW_ID:
		return true
	for panel in [settings_panel, render_panel, sound_panel, library_panel,
			creature_creator_panel, adopt_panel, _notifications_panel,
			_light_panel, _residents_panel, _camera_views_panel,
			_mind_panel, _chronicle_panel, _vessel_picker,
			aquascape_palette, _aquascape_view_bar,
			_history_popup, _story_popup, _water_popup, _alert_popup]:
		if panel != null and is_instance_valid(panel) and panel.visible \
				and panel.get_global_rect().has_point(mouse_pos):
			return true
	if _rail_flyout != null and _rail_flyout.visible \
			and _rail_flyout.get_global_rect().has_point(mouse_pos):
		return true
	if _follow_thought_strip != null and _follow_thought_strip.visible \
			and _follow_thought_strip.get_global_rect().has_point(mouse_pos):
		return true
	if _cheat_sheet != null and is_instance_valid(_cheat_sheet) \
			and _cheat_sheet.get_global_rect().has_point(mouse_pos):
		return true
	if footer_bar != null and footer_bar.visible \
			and footer_bar.get_global_rect().has_point(mouse_pos):
		return true
	if right_rail != null and right_rail.visible \
			and right_rail.get_global_rect().has_point(mouse_pos):
		return true
	if stats_bar != null and stats_bar.visible \
			and stats_bar.get_global_rect().has_point(mouse_pos):
		return true
	if portal_container != null and portal_container.visible \
			and portal_container.get_global_rect().has_point(mouse_pos):
		return true
	if left_cluster != null and left_cluster.visible \
			and left_cluster.get_global_rect().has_point(mouse_pos):
		return true
	var hovered: Control = vp.gui_get_hovered_control() if vp != null else null
	if hovered != null and hovered != display and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		if hovered is BaseButton or hovered is Range or hovered is LineEdit \
				or hovered is TextEdit or hovered is ItemList or hovered is TabBar \
				or hovered is TabContainer or hovered is PanelContainer \
				or hovered is ScrollContainer:
			return true
	return false


var _saved_time_scale: float = 1.0  # legacy; TimeAuthority owns live scale


func _push_time_pause(reason: String) -> void:
	if _sim != null:
		TimeAuthority.push_pause(_sim, reason)


func _pop_time_pause(reason: String) -> void:
	if _sim != null:
		TimeAuthority.pop_pause(_sim, reason)


func _toggle_pause() -> void:
	if _sim == null:
		return
	if float(_sim.time_scale) > 0.0:
		TimeAuthority.set_base_scale(float(_sim.time_scale))
		_saved_time_scale = float(_sim.time_scale)
		TimeAuthority.push_pause(_sim, "player")
	else:
		TimeAuthority.pop_pause(_sim, "player")
		_saved_time_scale = TimeAuthority.base_scale()
	_sync_viewport_update_mode(_aquascape.is_active)
	_sync_speed_hud()
	_haptic(12)


func _refresh_pause_chrome() -> void:
	# Wish #263 — pause must be unmistakable in the footer legend.
	if controls_hint == null:
		return
	var paused: bool = _sim != null and float(_sim.time_scale) <= 0.0
	if paused:
		controls_hint.text = tr("PAUSED — P to resume · Esc closes panels · F1 help")
		controls_hint.visible = true
		controls_hint.modulate = Color(1.0, 0.92, 0.55, 1.0)
		controls_hint.add_theme_color_override("font_color", Color(1.0, 0.9, 0.45))
		return
	# Don't clobber the motion-debug legend while it's active.
	if world != null and world.has_method("motion_debug_active") \
			and bool(world.motion_debug_active()):
		return
	if controls_hint.text.begins_with("Motion debug ON"):
		return
	controls_hint.modulate = Color.WHITE
	controls_hint.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	_refresh_controls_hint()


func _toggle_motion_debug() -> void:
	if world == null or not world.has_method("toggle_motion_debug"):
		return
	var on: bool = world.toggle_motion_debug()
	if controls_hint != null:
		controls_hint.text = tr("Motion debug ON — cyan=preferred_y green=home_y gold=band red=wall push (M)")
		controls_hint.visible = on
		if not on:
			_refresh_pause_chrome()
	_haptic(8)


func _set_time_scale(s: float) -> void:
	if _sim == null:
		return
	TimeAuthority.set_base_scale(s)
	_saved_time_scale = s
	if s > 0.0:
		# A speed choice is an explicit "run" — don't leave a soft pause latched.
		TimeAuthority.pop_pause(_sim, "player")
		TimeAuthority.pop_pause(_sim, "walkthrough")
	if not TimeAuthority.is_paused():
		_sim.time_scale = s
	_sync_viewport_update_mode(_aquascape.is_active)
	_sync_speed_hud()
	_haptic(12)


func _camera_views_open() -> bool:
	return _camera_views_panel != null and _camera_views_panel.visible and not _aquascape.is_active


func _on_one() -> void:
	if _camera_views_open():
		apply_camera_preset("front")
	elif _aquascape.is_active:
		_aquascape.snap_camera("top")
	else:
		_set_time_scale(1.0)


func _on_two() -> void:
	if _camera_views_open():
		apply_camera_preset("side")
	elif _aquascape.is_active:
		_aquascape.snap_camera("front")
	else:
		_set_time_scale(4.0)


func _on_three() -> void:
	if _camera_views_open():
		apply_camera_preset("top")
	elif _aquascape.is_active:
		_aquascape.snap_camera("side")
	else:
		_set_time_scale(16.0)


func _on_four() -> void:
	if _camera_views_open():
		apply_camera_preset("three_quarter")
	elif _aquascape.is_active:
		_aquascape.snap_camera("three_quarter")


func _on_five() -> void:
	if _camera_views_open():
		apply_camera_preset("low")
	elif _aquascape.is_active:
		_aquascape.set_tool("stone")


func _on_six() -> void:
	if _camera_views_open():
		apply_camera_preset("corner")
	elif _aquascape.is_active:
		_aquascape.set_tool("wood")


func _on_seven() -> void:
	if _aquascape.is_active:
		_aquascape.set_tool("dig")


func _on_eight() -> void:
	if _aquascape.is_active:
		_aquascape.set_tool("trim")


func _take_photo() -> void:
	preload("res://scripts/ui_sfx.gd").play("shutter")
	_clear_stuck_photo_look()
	_play_photo_flash()
	if _photo_framing:
		if _photo_strip != null:
			_photo_strip.visible = false
		if _photo_reveal != null:
			_photo_reveal.visible = false
	_set_hud_visible_for_photo(false)
	_request_photo_readback()


func _clear_stuck_photo_look() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	cfg.set("photo_handheld", false)
	cfg.set("photo_macro_mode", false)
	cfg.set("photo_horizon_roll_deg", 0.0)
	cfg.set("photo_sensor_noise", 0.0)
	_photo_fstop = 5.6
	AestheticsRuntime.apply_photo_mode_grade(cfg, false)
	if camera != null:
		camera.rotation.z = 0.0
	if _photo_framing:
		_sync_photo_strip_widgets()


func _play_photo_flash() -> void:
	if AccessibilityRuntime.avoid_flashes():
		return
	if _photo_flash == null or not is_instance_valid(_photo_flash):
		_photo_flash = ColorRect.new()
		_photo_flash.name = "PhotoFlash"
		_photo_flash.color = Color(1, 1, 1, 0)
		_photo_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_photo_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
		_photo_flash.z_index = 500
		add_child(_photo_flash)
	_photo_flash.visible = true
	_photo_flash.modulate.a = 0.42
	var tw := create_tween()
	tw.tween_property(_photo_flash, "modulate:a", 0.0, 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_photo_flash):
			_photo_flash.visible = false)


func _take_signature_shot() -> void:
	var cfg := _cfg()
	if cfg != null:
		AestheticsRuntime.apply_signature_shot(cfg, _sim)
		_apply_render_config()
	if world != null and world.has_method("begin_screenshot_boost"):
		world.begin_screenshot_boost(4.0)
	_set_hud_visible_for_photo(false)
	get_tree().create_timer(0.06).timeout.connect(_request_photo_readback)


var _photo_hud_state: Array = []

func _request_photo_readback(scale: int = 1) -> void:
	if not is_inside_tree():
		return
	if scale > 1 and sub_viewport != null:
		_photo_view_restore = sub_viewport.size
		sub_viewport.size = _photo_view_restore * clampi(scale, 1, 4)
		if world != null and world.has_method("begin_screenshot_boost"):
			world.begin_screenshot_boost(3.0)
	if not _request_viewport_image(_finish_photo_with_hud_restore, true):
		_set_hud_visible_for_photo(true)
		_restore_photo_chrome_after_shot()
		_show_photo_toast("Camera is busy — try again in a moment")


func _set_hud_visible_for_photo(visible: bool, fade: bool = false) -> void:
	if not visible:
		if not _photo_hud_state.is_empty():
			return
		for control in [top_hud, right_rail, footer_bar, _rail_flyout,
				_notifications_toast_layer, _feed_toast_panel, _immersive_exit_btn]:
			if is_instance_valid(control):
				_photo_hud_state.append({
					"node": weakref(control),
					"visible": control.visible,
					"alpha": control.modulate.a,
				})
				if fade and control.visible:
					_fade_photo_control(control, false, 0.0)
				else:
					control.visible = false
	else:
		for saved in _photo_hud_state:
			var control: Control = saved.node.get_ref() as Control
			if is_instance_valid(control):
				var back_a: float = float(saved.get("alpha", 1.0))
				if fade and bool(saved.visible):
					_fade_photo_control(control, true, back_a)
				else:
					control.visible = bool(saved.visible)
					control.modulate.a = back_a
		_photo_hud_state.clear()
	if not _photo_framing:
		_set_photo_letterbox(not visible)


func _fade_photo_control(control: Control, show: bool, target_a: float) -> void:
	if not is_instance_valid(control):
		return
	if control.has_meta(&"photo_fade"):
		var prev: Variant = control.get_meta(&"photo_fade")
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
	if AccessibilityRuntime.reduced_motion_enabled():
		control.visible = show
		control.modulate.a = target_a if show else 0.0
		if not show:
			control.visible = false
		return
	var fading: Control = control
	var tw: Tween = fading.create_tween()
	fading.set_meta(&"photo_fade", tw)
	if show:
		fading.visible = true
		fading.modulate.a = 0.0
		tw.tween_property(fading, "modulate:a", target_a, 0.18)
		return
	tw.tween_property(fading, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(fading):
			return
		if fading.modulate.a > 0.05:
			return
		fading.visible = false)


func _photo_crop_target_aspect(when_on: bool) -> float:
	var guide: float = _PhotoMode.aspect_for_crop_guide(_photo_crop_guide)
	if guide > 0.01:
		return guide
	if when_on:
		return 16.0 / 9.0
	return 0.0


func _set_photo_letterbox(on: bool) -> void:
	var sides := {
		"top": _photo_letterbox_top,
		"bottom": _photo_letterbox_bottom,
		"left": _photo_letterbox_left,
		"right": _photo_letterbox_right,
	}
	if not on:
		for key in sides.keys():
			var bar: ColorRect = sides[key]
			if bar != null and is_instance_valid(bar):
				bar.visible = false
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if display != null and display.get_rect().size.y > 1.0:
		vp = display.get_rect().size
	if vp.y < 1.0:
		return
	var target_aspect: float = _photo_crop_target_aspect(true)
	if target_aspect <= 0.01:
		return
	var bars: Dictionary = _PhotoMode.crop_mask_bars(vp, target_aspect)
	var gutter: Color = _integer_letterbox_color()
	for which in sides.keys():
		var thickness: float = float(bars.get(which, 0.0))
		var rect: ColorRect = sides[which]
		if thickness < 2.0:
			if rect != null and is_instance_valid(rect):
				rect.visible = false
			continue
		if rect == null or not is_instance_valid(rect):
			rect = ColorRect.new()
			rect.name = "PhotoLetterbox" + String(which).capitalize()
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.z_index = 490
			add_child(rect)
			match which:
				"top":
					_photo_letterbox_top = rect
				"bottom":
					_photo_letterbox_bottom = rect
				"left":
					_photo_letterbox_left = rect
				"right":
					_photo_letterbox_right = rect
		rect.color = gutter
		rect.visible = true
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		match which:
			"top":
				rect.offset_bottom = -(vp.y - thickness)
			"bottom":
				rect.offset_top = vp.y - thickness
			"left":
				rect.offset_right = -(vp.x - thickness)
			"right":
				rect.offset_left = vp.x - thickness


func _update_palette_debug_label(on: bool) -> void:
	if not on:
		if _palette_debug_label != null and is_instance_valid(_palette_debug_label):
			_palette_debug_label.visible = false
		return
	if _palette_debug_label == null or not is_instance_valid(_palette_debug_label):
		_palette_debug_label = Label.new()
		_palette_debug_label.name = "PaletteCountDebug"
		_palette_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_palette_debug_label.z_index = 120
		add_child(_palette_debug_label)
	PanelTheme.as_mono(_palette_debug_label, PanelTheme.SIZE_CAPTION)
	_palette_debug_label.add_theme_color_override("font_color", Color(0.92, 0.96, 0.72, 0.92))
	_palette_debug_label.text = tr("palette ≤48 · STYLE_GUIDE §8")
	_palette_debug_label.position = Vector2(10, 10)
	_palette_debug_label.visible = true


func _finish_photo_with_hud_restore(img: Image) -> void:
	if sub_viewport != null and _photo_view_restore != Vector2i.ZERO:
		sub_viewport.size = _photo_view_restore
		_photo_view_restore = Vector2i.ZERO
	_set_hud_visible_for_photo(true)
	_restore_photo_chrome_after_shot()
	if img != null and not img.is_empty():
		_finish_photo(img)
	else:
		_show_photo_toast("Photo capture unavailable — please try again")


# Save a photo as a POSTCARD: the shot plus a burned-in provenance strip and
# a seed-bearing filename (BROAD_DIRECTIONS #19). Previously this wrote a
# bare timestamped PNG, so a shared screenshot could not be traced back to
# the tank that made it, let alone recreated.
#
# NB: this is a coroutine — it awaits a frame so the caption text can be
# rasterised before the file is written. Callers need not await it.
func _finish_photo(img: Image) -> void:
	var dir: String = OS.get_user_data_dir() + "/captures"
	DirAccess.make_dir_recursive_absolute(dir)
	var tank_seed: int = _tank_seed()
	var caption: String = _photo_export_caption()
	var out: Image = _photo_export_upscale(img)
	out = TankShare.add_caption_strip(out, caption)
	# MUST await: _burn_caption_text yields a frame for the text viewport to
	# render, so calling it bare would save the PNG before the blit landed.
	await _burn_caption_text(out, caption)
	var look_id: String = ""
	var cfg_fn := _cfg()
	if cfg_fn != null and cfg_fn.get("render_look") != null:
		look_id = String(cfg_fn.render_look)
	var path: String = dir + "/" + TankShare.postcard_filename(
			tank_seed, int(Time.get_unix_time_from_system()), look_id)
	out.save_png(path)
	var shown: String = _note_album_pair(path)
	# Sidecar carries the full share code, so a saved postcard can be turned
	# back into a tank even though the PNG's own metadata will not survive
	# being sent anywhere.
	var code: String = share_code()
	if not code.is_empty():
		var f := FileAccess.open(path.get_basename() + ".txt", FileAccess.WRITE)
		if f != null:
			f.store_string("%s\n%s\n" % [caption, code])
			f.close()
	var lg: Node = AppServices.app_log()
	if lg != null and lg.has_method("info"):
		lg.info("photo", "postcard saved: %s" % path)
	_haptic(25)
	_show_photo_toast(shown if shown != "" else path)


var _photo_album: PanelContainer = null


func _close_photo_album() -> void:
	if _photo_album != null and is_instance_valid(_photo_album):
		_photo_album.queue_free()
	_photo_album = null


func _open_photo_album() -> void:
	if _photo_album != null and is_instance_valid(_photo_album):
		_close_photo_album()
		return
	_photo_album = PanelContainer.new()
	_photo_album.name = "PhotoAlbum"
	PanelTheme.apply_panel_chrome(_photo_album, true)
	_photo_album.set_anchors_preset(Control.PRESET_CENTER)
	_photo_album.custom_minimum_size = Vector2(520, 360)
	_photo_album.position = get_viewport().get_visible_rect().size * 0.5 - Vector2(260, 180)
	_photo_album.z_index = 90
	var shell: Dictionary = PanelTheme.make_panel_shell("Album", _close_photo_album)
	_photo_album.add_child(shell.root)
	var box: VBoxContainer = shell.body
	var grid := GridContainer.new()
	grid.columns = 4
	box.add_child(grid)
	var names: PackedStringArray = []
	var dir := DirAccess.open("user://captures")
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if fname.ends_with(".png"):
				names.append(fname)
			fname = dir.get_next()
		dir.list_dir_end()
	names.sort()
	var start: int = maxi(0, names.size() - 8)
	for i in range(start, names.size()):
		var img := Image.load_from_file(ProjectSettings.globalize_path("user://captures/" + names[i]))
		if img == null or img.is_empty():
			continue
		img.resize(112, 63, Image.INTERPOLATE_BILINEAR)
		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(112, 63)
		thumb.texture = ImageTexture.create_from_image(img)
		grid.add_child(thumb)
	var cfg_album := _cfg()
	var first_path: String = "" if cfg_album == null else String(cfg_album.get("album_first"))
	if first_path != "" and FileAccess.file_exists(first_path) and names.size() > 0:
		var pair_row := HBoxContainer.new()
		box.add_child(pair_row)
		var then_img := Image.load_from_file(first_path)
		var now_img := Image.load_from_file(ProjectSettings.globalize_path("user://captures/" + names[names.size() - 1]))
		if then_img != null and now_img != null and not then_img.is_empty() and not now_img.is_empty():
			then_img.resize(160, 90, Image.INTERPOLATE_BILINEAR)
			now_img.resize(160, 90, Image.INTERPOLATE_BILINEAR)
			var then_rect := TextureRect.new()
			then_rect.texture = ImageTexture.create_from_image(then_img)
			then_rect.tooltip_text = tr("Then")
			var now_rect := TextureRect.new()
			now_rect.texture = ImageTexture.create_from_image(now_img)
			now_rect.tooltip_text = tr("Now")
			pair_row.add_child(then_rect)
			pair_row.add_child(now_rect)
	add_child(_photo_album)


func _note_album_pair(path: String) -> String:
	var cfg: Node = _cfg()
	if cfg == null:
		return ""
	var days: float = 0.0
	if _sim != null and _sim.has_method("tank_age_days"):
		days = float(_sim.tank_age_days())
	var first: String = String(cfg.get("album_first"))
	if days < 7.0:
		if first == "":
			cfg.set("album_first", path)
		return ""
	if first == "" or not FileAccess.file_exists(first):
		return ""
	var then_img: Image = Image.load_from_file(first)
	var now_img: Image = Image.load_from_file(path)
	if then_img == null or now_img == null or then_img.is_empty() or now_img.is_empty():
		return ""
	then_img.convert(Image.FORMAT_RGBA8)
	now_img.convert(Image.FORMAT_RGBA8)
	var height: int = mini(then_img.get_height(), now_img.get_height())
	var then_w: int = then_img.get_width()
	var now_w: int = now_img.get_width()
	var pair := Image.create(then_w + now_w, height, false, Image.FORMAT_RGBA8)
	pair.blit_rect(then_img, Rect2i(0, 0, then_w, height), Vector2i.ZERO)
	pair.blit_rect(now_img, Rect2i(0, 0, now_w, height), Vector2i(then_w, 0))
	var pair_path: String = path.get_basename() + "_then_now.png"
	pair.save_png(pair_path)
	return pair_path


# Current tank's seed, from the sim (it is already saved with the tank).
func _tank_seed() -> int:
	if _sim != null and _sim.get("tank_seed") != null:
		return int(_sim.tank_seed)
	return 0


# VISUAL_TRUTH_500 #400 — scenario, sim day, and look burned into exports.
func _photo_export_caption() -> String:
	var parts: Array[String] = []
	var scenario: String = _photo_scenario_name()
	if not scenario.is_empty():
		parts.append(scenario)
	if _sim != null and _sim.has_method("sim_day_label"):
		var day: String = String(_sim.sim_day_label()).strip_edges()
		if not day.is_empty():
			parts.append(day)
	var look: String = _photo_look_name()
	if not look.is_empty():
		parts.append(look)
	if parts.is_empty():
		return TankShare.caption(_share_info())
	return " · ".join(parts)


func _photo_scenario_name() -> String:
	var cfg := _cfg()
	if cfg == null:
		return ""
	var sid: String = String(cfg.scenario_template_id).strip_edges()
	if not sid.is_empty():
		for sc: Dictionary in ScenarioPicker.SCENARIOS:
			if String(sc.get("id", "")) == sid:
				return String(sc.get("name", "")).strip_edges()
	var preset_key: String = String(cfg.tank_preset)
	var preset: Dictionary = _TankConfigScript.TANK_PRESETS.get(preset_key, {})
	return String(preset.get("label", "")).strip_edges()


func _photo_look_name() -> String:
	var cfg := _cfg()
	if cfg == null or cfg.get("render_look") == null:
		return ""
	var look_id: String = _RenderLook.resolve_id(String(cfg.render_look))
	var look: Dictionary = _RenderLook.LOOKS.get(look_id, {})
	var label: String = String(look.get("label", look_id)).strip_edges()
	return label if not label.is_empty() else look_id


func _photo_export_upscale(img: Image) -> Image:
	if img == null or img.is_empty():
		return img
	var look_id: String = "pixel"
	var cfg := _cfg()
	if cfg != null and cfg.get("render_look") != null:
		look_id = _RenderLook.resolve_id(String(cfg.render_look))
	var mode := Image.INTERPOLATE_NEAREST \
		if look_id == "pixel" else Image.INTERPOLATE_BILINEAR
	var out: Image = img.duplicate()
	var w: int = img.get_width()
	var h: int = img.get_height()
	out.resize(w * PHOTO_EXPORT_SCALE, h * PHOTO_EXPORT_SCALE, mode)
	return out


# Facts for the postcard caption + share code.
func _share_info() -> Dictionary:
	var info: Dictionary = {"seed": _tank_seed()}
	var saves: Node = AppServices.tank_saves()
	if saves != null:
		var meta: Dictionary = saves.get_tank_meta(int(saves.active_slot))
		var nm: String = String(meta.get("name", "")).strip_edges()
		if not nm.is_empty():
			info["tank_name"] = nm
	if _sim != null:
		if _sim.has_method("sim_day_label"):
			info["sim_day"] = _sim.sim_day_label()
		if _sim.get("fish") != null:
			info["fish"] = (_sim.fish as Array).size()
		if _sim.get("plants") != null:
			info["plants"] = (_sim.plants as Array).size()
		var species_names: Array[String] = []
		for f in _sim.fish:
			if not is_instance_valid(f) or f.get("species") == null:
				continue
			var sp: String = String(f.species)
			if sp.is_empty() or species_names.has(sp):
				continue
			species_names.append(sp)
			if species_names.size() >= 2:
				break
		if not species_names.is_empty():
			info["species"] = ", ".join(species_names)
	var cfg_look := _cfg()
	if cfg_look != null and cfg_look.get("render_look") != null:
		info["look"] = String(cfg_look.render_look)
	return info


# Shareable code for this tank — seed plus the few config values that decide
# how it looks and stocks. Public so a panel or the pad menu can copy it.
func share_code() -> String:
	var cfg: Node = _cfg()
	if cfg == null:
		return ""
	var subset: Dictionary = {}
	for key in TankShare.SHARED_KEYS:
		var v: Variant = cfg.get(key)
		if key == "palette_name" and (v == null or String(v).is_empty()):
			v = AestheticsRuntime.biotope_palette_key(cfg)
		if v != null:
			subset[key] = v
	return TankShare.make_code(_tank_seed(), subset)


# Put the share code on the clipboard and tell the player.
func copy_share_code() -> void:
	var code: String = share_code()
	if code.is_empty():
		return
	DisplayServer.clipboard_set(code)
	_show_photo_toast("Tank code copied — seed %s"
			% TankShare.seed_label(_tank_seed()))
	var lg: Node = AppServices.app_log()
	if lg != null and lg.has_method("info"):
		lg.info("share", "tank code copied (seed %d)" % _tank_seed())


# Draw the caption into the darkened strip TankShare reserved. Rendering text
# into an Image needs a rasteriser, so a throwaway SubViewport holding a
# Label is used and its texture blitted in. Burned pixels rather than PNG
# metadata: every chat app and social platform strips metadata, so it would
# survive exactly zero shares.
func _burn_caption_text(img: Image, text: String) -> void:
	if img == null or text.strip_edges().is_empty():
		return
	var rect: Rect2i = TankShare.caption_rect(img)
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	var vp := SubViewport.new()
	vp.size = rect.size
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0))
	lbl.size = rect.size
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	vp.add_child(lbl)
	add_child(vp)
	# One frame for the viewport to render before reading it back.
	await RenderingServer.frame_post_draw
	var tex: ViewportTexture = vp.get_texture()
	if tex != null:
		var caption_img: Image = tex.get_image()
		if caption_img != null:
			caption_img.convert(img.get_format())
			img.blend_rect(caption_img,
					Rect2i(Vector2i.ZERO, caption_img.get_size()), rect.position)
	vp.queue_free()


func _save_timelapse_frame(img: Image, frame_path: String) -> void:
	img.save_png(frame_path)


# Defer GPU readback until after the viewport finishes presenting.
func _request_viewport_image(on_ready: Callable, post_processed: bool = false) -> bool:
	if sub_viewport == null or not is_instance_valid(sub_viewport):
		return false
	var frame: int = Engine.get_process_frames()
	if _viewport_capture_busy \
			or frame - _last_viewport_capture_frame < VIEWPORT_CAPTURE_FRAME_GAP:
		return false
	_viewport_capture_busy = true
	_run_viewport_capture(on_ready, post_processed)
	return true


func _run_viewport_capture(on_ready: Callable, post_processed: bool = false) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = null
	if sub_viewport != null and is_instance_valid(sub_viewport):
		var source: SubViewport = _post_viewport if post_processed and is_instance_valid(_post_viewport) else sub_viewport
		var tex: ViewportTexture = source.get_texture()
		if tex != null:
			img = tex.get_image()
	_viewport_capture_busy = false
	_last_viewport_capture_frame = Engine.get_process_frames()
	if img != null and img.get_width() > 0 and img.get_height() > 0:
		if is_inside_tree() and on_ready.is_valid():
			on_ready.call(img)
	elif on_ready == _finish_photo_with_hud_restore and is_inside_tree():
		_finish_photo_with_hud_restore(null)


# ---- Timelapse mode ----
# Press T to start recording. Auto-dumps a frame every 0.5 real seconds into
# captures/timelapse_<timestamp>/. Press T again to stop. The user assembles
# the PNG sequence into a GIF/MP4 via their favorite tool.
var _timelapse_active: bool = false
var _timelapse_dir: String = ""
var _timelapse_index: int = 0
var _timelapse_accum: float = 0.0
const TIMELAPSE_INTERVAL: float = 0.5


func _record_five_seconds() -> void:
	if not _timelapse_active:
		_toggle_timelapse()
	_timelapse_until = Time.get_ticks_msec() / 1000.0 + 5.0


func _toggle_timelapse() -> void:
	if _timelapse_active:
		_timelapse_active = false
		print_verbose("[walstad_loom] timelapse stopped: ", _timelapse_index, " frames in ", _timelapse_dir)
	else:
		if not is_pond_mode():
			apply_pond_mode(true)
		var ts: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
		_timelapse_dir = OS.get_user_data_dir() + "/captures/pond_timelapse_" + ts
		DirAccess.make_dir_recursive_absolute(_timelapse_dir)
		_timelapse_index = 0
		_timelapse_accum = 0.0
		_timelapse_active = true
		print_verbose("[walstad_loom] timelapse started: ", _timelapse_dir)


# ---- Dance moment capture (Sound Studio) ----
var _dance_capture_active: bool = false
var _dance_capture_dir: String = ""
var _dance_capture_index: int = 0
var _dance_capture_accum: float = 0.0
const DANCE_CAPTURE_INTERVAL: float = 0.1
const DANCE_CAPTURE_FRAMES: int = 20


func capture_dance_moment() -> void:
	if _dance_capture_active:
		return
	var ts: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	_dance_capture_dir = OS.get_user_data_dir() + "/captures/dance_" + ts
	DirAccess.make_dir_recursive_absolute(_dance_capture_dir)
	_dance_capture_index = 0
	_dance_capture_accum = 0.0
	_dance_capture_active = true
	var world_node := get_node_or_null("SubViewport/World")
	if world_node != null and world_node.has_method("begin_screenshot_boost"):
		world_node.begin_screenshot_boost(3.0)
	_set_hud_visible_for_photo(false)
	_request_viewport_image(_save_dance_hero)


func _save_dance_hero(img: Image) -> void:
	if img == null:
		return
	var path: String = _dance_capture_dir + "/hero.png"
	img.save_png(path)
	print_verbose("[walstad_loom] dance hero saved: ", path)


func _save_dance_frame(img: Image, frame_path: String) -> void:
	if img != null:
		img.save_png(frame_path)


func _finish_dance_capture() -> void:
	_dance_capture_active = false
	_set_hud_visible_for_photo(true)
	print_verbose("[walstad_loom] dance capture done: ", _dance_capture_dir)
	_haptic(25)
	_show_photo_toast(_dance_capture_dir + "/hero.png")


# ---- Follow-cam ----

# Public follow API. One creature, one presentation mode. Used by the Residents
# panel, click/tap picking, cycling, and the portal toggle.
# World-space height of a followed creature, for framing. Falls back to a
# small-tetra default rather than 0 — an unknown subject should still get a
# close-up, just a conservative one.
func _follow_subject_height(creature: Node) -> float:
	if creature == null or not is_instance_valid(creature):
		return 0.6
	# HOLISTIC #024 — live size so fry and grown adults frame differently.
	if creature.has_method("effective_size"):
		return clampf(float(creature.call("effective_size")) * 5.2, 0.25, 3.0)
	var scale_v: Variant = creature.get("adult_voxel_scale")
	if scale_v != null:
		return clampf(float(scale_v) * 5.2, 0.25, 3.0)
	return 0.6


func _follow_subject_is_hiding() -> bool:
	if _follow_target == null:
		return false
	if _follow_target.get("_asleep") == true:
		return true
	var mode_v: Variant = _follow_target.get("current_mode")
	if mode_v == null:
		return false
	var mode_i: int = int(mode_v)
	return mode_i == 4 or mode_i == 5


func _school_follow_aim(self_pos: Vector3) -> Vector3:
	if _sim == null or _follow_target == null or _follow_target.get("species") == null:
		return self_pos
	var sp: String = String(_follow_target.species)
	var others: Array = []
	for f in _sim.fish:
		if f == _follow_target or not is_instance_valid(f):
			continue
		if f.get("species") == null or String(f.species) != sp:
			continue
		others.append(f.global_position)
	if others.is_empty():
		return self_pos
	return CameraController.school_centroid(self_pos, others)


func _tick_follow_occlusion(subject_pos: Vector3, dt: float) -> void:
	# HOLISTIC #025 — sustained plant occlusion nudges orbit aim; intentional
	# hiding (sleep / rest / flee) leaves the subject visually hidden.
	if camera == null or _follow_target == null:
		_follow_los_blocked_s = 0.0
		_follow_los_nudge = _follow_los_nudge.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * dt))
		return
	var intentional_hide: bool = _follow_target.get("_asleep") == true
	var mode_v: Variant = _follow_target.get("current_mode")
	if mode_v != null:
		var mode_i: int = int(mode_v)
		# Fish.Mode: FLEE=4, REST=5 — intentional hide stays visually hidden.
		if mode_i == 4 or mode_i == 5:
			intentional_hide = true
	var plants: Array = SimGate.query_plants_in_radius(_sim, subject_pos, 5.5)
	var blocked: bool = not intentional_hide \
			and not MotionStaging.clear_to_camera(subject_pos, camera, plants)
	if blocked:
		_follow_los_blocked_s += dt
	else:
		_follow_los_blocked_s = maxf(0.0, _follow_los_blocked_s - dt * 1.6)
	var want_nudge: Vector3 = Vector3.ZERO
	if blocked and _follow_los_blocked_s >= FOLLOW_OCCLUDE_HOLD_S:
		var ideal: Vector3 = MotionStaging.prefer_visible_site(
			subject_pos, camera, plants, 0.5)
		# Fish would move toward `ideal`; camera target moves opposite a little
		# so the subject peeks past foliage without chasing every leaf.
		var delta: Vector3 = ideal - subject_pos
		want_nudge = (-delta * 0.45).limit_length(FOLLOW_OCCLUDE_MAX)
		yaw += _follow_slide_sign * dt * 0.42
	var nk: float = 1.0 - exp(-FOLLOW_LERP_K * 0.35 * dt)
	_follow_los_nudge = _follow_los_nudge.lerp(want_nudge, nk)


func follow_creature(creature: Node, mode: int = FollowMode.PIP) -> void:
	if creature == null or not is_instance_valid(creature) or not (creature is Node3D):
		return
	# Exiting creatures can still be instance-valid for a frame; skip until seated.
	if not (creature as Node3D).is_inside_tree():
		return
	# Remember the shot the player had, so leaving a follow does not strand
	# them nose-to-glass. Captured on ENTRY only — re-following while already
	# followed must not overwrite it with the pushed-in radius.
	if _follow_mode != FollowMode.CINEMATIC:
		_follow_saved_radius = radius
	if _follow_target != creature:
		_reset_pigment_on_cut()
		# Watching a snail, shrimp or clam still addresses the whole tank.
		if (is_instance_valid(_follow_target) and _follow_target is Fish) or creature is Fish:
			_clear_follow_thought_ui()
		_follow_inner_thought_last_line = ""
		_follow_inner_thought_cd = 0.0
		_follow_reticle_age = 0.0
		_follow_hold_valid = false
		_follow_slide_sign = -_follow_slide_sign
	_follow_target = creature as Node3D
	_switch_chat_recipient(_follow_target as Fish)
	_follow_mode = mode
	_auto_orbit = false
	if creature is Fish and _sim != null:
		var ai: Node = AppServices.ai_director()
		if ai != null and ai.has_method("set_followed_fish"):
			ai.set_followed_fish(String(creature.id))
		MindScheduler.precache_for_fish(creature as Fish, _sim)
		if _sim.has_method("request_creature_thought"):
			var thought: String = String(_sim.request_creature_thought(creature, "follow")).strip_edges()
			var cfg := _cfg()
			if thought != "" and cfg != null and bool(cfg.effective_fish_thought_voice_enabled()):
				_show_follow_thought_typewriter(creature as Fish, _creature_display_name(creature), thought)
	if portal_container != null:
		portal_container.visible = (mode != FollowMode.OFF)
	_update_portal_pip()
	_sync_rail_toggles()
	follow_target_changed.emit(_follow_target)


# Switch how the current target is presented (PIP <-> CINEMATIC). No-op when
# nothing is being followed.
func set_follow_mode(mode: int) -> void:
	if _follow_target == null or not is_instance_valid(_follow_target):
		return
	_follow_mode = mode
	if portal_container != null:
		portal_container.visible = (mode != FollowMode.OFF)
	_update_portal_pip()
	_sync_rail_toggles()


# Stop following entirely: clears the target and hides the portal + info panel.
func clear_follow() -> void:
	var had_follow := _follow_target != null
	var leaving_fish := _chat_recipient != 0
	if had_follow:
		_reset_pigment_on_cut()
	# Give the player back the shot they had before the push-in (#8).
	if _follow_mode == FollowMode.CINEMATIC and _follow_saved_radius > 0.0:
		radius = _follow_saved_radius
		_apply_camera()
	_follow_saved_radius = 0.0
	_follow_target = null
	_switch_chat_recipient(null)
	_follow_mode = FollowMode.OFF
	_follow_chasing = false
	_follow_los_blocked_s = 0.0
	_follow_los_nudge = Vector3.ZERO
	_cinema_active = false
	if leaving_fish:
		_clear_follow_thought_ui()
	if portal_container != null:
		portal_container.visible = false
	_update_portal_pip()
	_sync_rail_toggles()
	follow_target_changed.emit(null)


# Manual camera control (presets, projection, pan) breaks a CINEMATIC follow but
# leaves a PIP overlay alone — the magnifier is independent of the main camera.
func _release_cinematic_follow() -> void:
	if _follow_mode == FollowMode.CINEMATIC:
		clear_follow()


# ESC handler — full stop (kept under the original bound name).
func _clear_follow() -> void:
	clear_follow()


# ---- Cycling through residents ----

func set_cycle_scope(scope: int) -> void:
	_cycle_scope = scope


func get_cycle_scope() -> int:
	return _cycle_scope


# Ordered roster that next/prev walks, filtered by the active scope.
func _cycle_pool() -> Array:
	if _sim == null or not _sim.has_method("living_creatures"):
		return []
	var all: Array = _sim.living_creatures()
	match _cycle_scope:
		CycleScope.FAVORITES:
			var favs: Array = []
			for c in all:
				if _sim.has_method("is_favorite") and _sim.is_favorite(c):
					favs.append(c)
			return favs
		CycleScope.SPECIES:
			if _follow_target == null or not is_instance_valid(_follow_target) \
					or _follow_target.get("species") == null:
				return all
			var sp: String = String(_follow_target.species)
			var same: Array = []
			for c in all:
				if c.get("species") != null and String(c.species) == sp:
					same.append(c)
			return same
		_:
			return all


# Advance follow to the next (+1) / previous (-1) creature in scope. Only acts
# while already following — arrow keys don't start a follow from nothing.
func cycle_follow(dir: int) -> void:
	if _follow_mode == FollowMode.OFF:
		return
	var pool: Array = _cycle_pool()
	if pool.is_empty():
		return
	var idx: int = pool.find(_follow_target)
	var n: int = pool.size()
	var next_idx: int = 0 if idx < 0 else (((idx + dir) % n) + n) % n
	_follow_handoff_s = 0.7
	follow_creature(pool[next_idx], _follow_mode)
	_haptic(8)


func _on_creature_added(c: Node) -> void:
	if not c is Fish:
		return
	if not _opening_settled:
		_boot_had_fish = true
		return
	if _boot_had_fish or _first_fish_marked:
		return
	if _sim == null or _sim.get("fish") == null or (_sim.fish as Array).size() != 1:
		return
	_first_fish_marked = true
	var who: String = _creature_display_name(c)
	_push_notification("story", "info", "The first fish",
		"%s is in the water." % who, true, {"subject_id": String(c.get("id"))})
	follow_creature(c, FollowMode.CINEMATIC)
	var tw := create_tween()
	tw.tween_interval(2.4)
	tw.tween_callback(func() -> void:
		if _follow_target == c:
			clear_follow())


# A followed creature left the tank — hand off to the next one in scope (or stop)
# and let the player know who swam on.
func _on_creature_removed(c: Node) -> void:
	if c == null or not is_inside_tree():
		return
	# Memorial: a favorite has died — mark it even if we weren't following it.
	# COMMS #361 — window multiple deaths into one summary toast.
	if _sim != null and _sim.has_method("is_favorite") and _sim.is_favorite(c):
		var fav_name: String = _creature_display_name(c)
		_note_resident_death(fav_name)
		if _sim.has_method("_note_ai_event"):
			_sim._note_ai_event("creature_died", "%s, a favorite, has died" % fav_name)
	# Follow handoff — only when the departed creature was the one we followed.
	if c != _follow_target:
		return
	var name_str: String = _creature_display_name(c)
	var nxt: Node = null
	for cand in _cycle_pool():
		if cand != c and is_instance_valid(cand):
			nxt = cand
			break
	if nxt != null:
		follow_creature(nxt, _follow_mode)
	else:
		clear_follow()
	# Follow-handoff "swam on" is ambient — skip toast when death summary pending.
	if name_str != "" and has_method("push_notification") \
			and not bool(_comms_state.get("death_pending", false)):
		_push_notification("residents", "info", "Residents", "%s swam on" % name_str, true)


func _toggle_follow_favorite() -> void:
	if _sim == null or _follow_target == null or not is_instance_valid(_follow_target):
		return
	if _sim.has_method("toggle_favorite"):
		_sim.toggle_favorite(_follow_target)


func _toggle_follow_presentation() -> void:
	if _follow_target == null:
		return
	set_follow_mode(FollowMode.PIP if _follow_mode == FollowMode.CINEMATIC else FollowMode.CINEMATIC)


func _mouse_over_porthole() -> bool:
	if portal_container == null or not portal_container.visible:
		return false
	if portal_display == null or not portal_display.visible:
		return false
	return portal_display.get_global_rect().has_point(portal_display.get_global_mouse_position())


func _adjust_portal_zoom(factor: float) -> void:
	_portal_zoom = clampf(_portal_zoom * factor, PORTAL_ZOOM_MIN, PORTAL_ZOOM_MAX)
	if _portal_mat != null:
		_portal_mat.set_shader_parameter("zoom", _portal_zoom)


func _mouse_over_portal_card() -> bool:
	if portal_container == null or not portal_container.visible:
		return false
	return portal_container.get_global_rect().has_point(portal_container.get_global_mouse_position())


func _on_portal_name_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT and _follow_target != null:
		_prompt_rename(_follow_target)


# Small dialog to give a creature a custom name. Writes the instance field AND
# the saved genome so it survives a reload (fish/shrimp persist via genome,
# snail/clam via the instance field).
func _prompt_rename(creature: Node) -> void:
	if creature == null or not is_instance_valid(creature):
		return
	if _rename_dialog == null:
		_rename_dialog = AcceptDialog.new()
		_rename_dialog.title = "Rename creature"
		_rename_dialog.ok_button_text = "Rename"
		_rename_edit = LineEdit.new()
		_rename_edit.custom_minimum_size = Vector2(260, 0)
		_rename_edit.max_length = 24
		_rename_dialog.add_child(_rename_edit)
		_rename_dialog.register_text_enter(_rename_edit)
		_rename_dialog.confirmed.connect(_on_rename_confirmed)
		add_child(_rename_dialog)
	_rename_target = creature
	_rename_edit.text = _creature_display_name(creature)
	_rename_dialog.popup_centered()
	_rename_edit.grab_focus()
	_rename_edit.select_all()


func _on_rename_confirmed() -> void:
	if _rename_target == null or not is_instance_valid(_rename_target) or _rename_edit == null:
		return
	var nm: String = _rename_edit.text.strip_edges()
	if nm == "":
		return
	var old_nm: String = _creature_display_name(_rename_target)
	for k in ["fish_name", "shrimp_name", "snail_name", "clam_name"]:
		if _rename_target.get(k) != null:
			_rename_target.set(k, nm)
			var g: Variant = _rename_target.get("_saved_genome")
			if g is Dictionary:
				(g as Dictionary)[k] = nm
			break
	if _rename_target is Fish and _sim != null and _sim.has_method("append_fish_journal_entry"):
		var line: String = MakeItThere.naming_journal_line(old_nm, nm)
		if line != "":
			_sim.append_fish_journal_entry(_rename_target as Fish, line,
					PackedStringArray(["naming", "consecration"]))
			if is_instance_valid(_rename_target) and (_rename_target as Fish).has_method("pulse_affect_cue"):
				(_rename_target as Fish).pulse_affect_cue()
	if _portal_name_lbl != null and _rename_target == _follow_target:
		_portal_name_lbl.text = nm
	if _rename_target is Fish:
		KeeperInput.on_creature_named(_rename_target as Fish, nm)
	follow_target_changed.emit(_follow_target)


# Best display name for a creature (fish/shrimp/snail/clam), else a type label.
func _creature_display_name(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	for key in ["fish_name", "shrimp_name", "snail_name", "clam_name", "_display_name"]:
		if node.get(key) != null and String(node.get(key)) != "":
			return String(node.get(key))
	return _creature_label(node).capitalize()


func _make_portal_ctrl_btn(txt: String, tip: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.tooltip_text = tip
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(30, 24)
	b.add_theme_font_size_override("font_size", 14)
	return b


# Keep a faint gold ★ floating above each favorited creature so you can spot
# them swimming. Driven by SimDriver.favorites_changed; the star is a billboarded
# fixed-size Label3D parented to the creature (so it tracks + survives its death
# via the parent's queue_free). No creature-script changes needed.
func _refresh_favorite_halos() -> void:
	if _sim == null or not _sim.has_method("favorite_creatures"):
		return
	var want: Dictionary = {}
	for c in _sim.favorite_creatures():
		if is_instance_valid(c) and c is Node3D:
			want[c.get_instance_id()] = c
	# Drop halos for creatures that are no longer favorites (or are gone).
	for id in _fav_halos.keys():
		if not want.has(id):
			var h: Variant = _fav_halos[id]
			if is_instance_valid(h):
				h.queue_free()
			_fav_halos.erase(id)
	# Add a star for any newly favorited creature.
	for id in want:
		if _fav_halos.has(id):
			continue
		var c: Node3D = want[id]
		var star := Label3D.new()
		var is_g: bool = _sim.has_method("is_guardian_creature") \
			and _sim.is_guardian_creature(c)
		if is_g:
			star.text = "◆"
			star.modulate = Color(0.55, 0.88, 1.0)
		else:
			star.text = "★"
			star.modulate = Color(1.0, 0.85, 0.3)
		star.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		star.fixed_size = true
		star.pixel_size = 0.0006
		PanelTheme.apply_hud_label3d_outline(star)
		star.position = Vector3(0.0, 0.55, 0.0)
		c.add_child(star)
		_fav_halos[id] = star


func _voice_ui_enabled() -> bool:
	var cfg := _cfg()
	return cfg == null or not bool(cfg.sentience_voice_off)


func _on_guardian_spoke(text: String, speaker: Fish, action: String) -> void:
	if not _voice_ui_enabled() or text.strip_edges() == "":
		return
	if speaker != null and is_instance_valid(speaker):
		_pulse_creature_affect(speaker)
	var nm: String = _creature_display_name(speaker) if speaker != null else "Tank voice"
	var important: bool = action in ["enable_autofeed", "drop_feed", "lost", "intro", "successor"]
	var line: String = text.strip_edges()
	if action == "refined" and line == _last_guardian_line_shown:
		return
	var sev: String = "important" if important else "info"
	var track_recap: bool = action == "away_recap"
	if action == "refined":
		_defer_voice_presentation(func() -> void:
			_present_guardian_toast(nm, line, sev, important, false)
			_last_guardian_line_shown = line, VOICE_BODY_FIRST_DELAY_S)
		return
	var delay: float = VOICE_TEMPLATE_DELAY_S
	_defer_voice_presentation(func() -> void:
		_present_guardian_toast(nm, line, sev, important, track_recap)
		_last_guardian_line_shown = line, delay)


func _on_guardian_recap_streaming(text: String) -> void:
	if not _voice_ui_enabled() or text.strip_edges() == "":
		return
	if _guardian_recap_toast_body != null and is_instance_valid(_guardian_recap_toast_body):
		_guardian_recap_toast_body.text = text.strip_edges()
		# Text is still arriving — do not let it fade mid-sentence.
		if _guardian_recap_toast != null and is_instance_valid(_guardian_recap_toast):
			_guardian_recap_toast.hold(Toast.dwell_for(text))


func _present_guardian_toast(title: String, body: String, severity: String,
		important: bool, track_recap: bool) -> void:
	if not has_method("push_notification"):
		return
	_guardian_recap_toast_body = null
	_guardian_recap_toast = null
	if track_recap:
		var pair: String = _moment_return_pair()
		if pair != "":
			body = body + "\n" + pair
	_push_notification("guardian", severity, title, body, important)
	if not track_recap:
		return
	# Grab the toast that push just spawned so streamed recap text can be
	# written into it. Asks the component for its body label rather than
	# walking the tree for "the Label at index 1".
	if _notifications_toast_layer == null:
		return
	for i in range(_notifications_toast_layer.get_child_count() - 1, -1, -1):
		var t := _notifications_toast_layer.get_child(i) as Toast
		if t != null and is_instance_valid(t) and not t.is_dismissing():
			_guardian_recap_toast = t
			_guardian_recap_toast_body = t.body_label()
			break


func _on_fish_thought_spoke(speaker: Fish, text: String) -> void:
	if text.strip_edges() == "" or speaker == null:
		return
	var cfg := _cfg()
	if cfg != null and not bool(cfg.effective_fish_thought_voice_enabled()):
		if is_instance_valid(speaker) and speaker.has_method("answer_affect_cue"):
			speaker.answer_affect_cue("gaze_lock")
		return
	if not _voice_ui_enabled():
		return
	if is_instance_valid(speaker):
		_pulse_creature_affect(speaker)
	var fish_id: String = String(speaker.id) if speaker != null else ""
	var nm: String = _creature_display_name(speaker)
	var line: String = text.strip_edges()
	var follow_this: bool = _follow_target == speaker and is_instance_valid(speaker)
	_defer_voice_presentation(func() -> void:
		var sp: Fish = _fish_by_id(fish_id)
		if follow_this and sp != null:
			var is_reply: bool = MindConversation.session_active(sp)
			_show_follow_thought_typewriter(sp, nm, line, is_reply)
		elif has_method("push_notification"):
			_push_notification("fish_thought", "info", nm, line, false)
		var audio := get_node_or_null("AmbientAudio")
		if audio != null and audio.has_method("on_fish_thought") and sp != null:
			audio.on_fish_thought(sp, line, false), VOICE_BODY_FIRST_DELAY_S)


func _pulse_creature_affect(creature: Node) -> void:
	if creature == null or not is_instance_valid(creature):
		return
	if creature.has_method("pulse_affect_cue"):
		creature.pulse_affect_cue()
		return


func _defer_voice_presentation(show_fn: Callable, delay_s: float = VOICE_BODY_FIRST_DELAY_S) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var wait_s: float = maxf(delay_s, 0.05)
	# SceneTree timers outlive their scene. A bound method disconnects when
	# this controller is freed; a self-owned lambda still attempts to run.
	get_tree().create_timer(wait_s).timeout.connect(
		_deliver_voice_presentation.bind(show_fn), CONNECT_ONE_SHOT)


func _deliver_voice_presentation(show_fn: Callable) -> void:
	if is_inside_tree() and not is_queued_for_deletion() and show_fn.is_valid():
		show_fn.call()


func _fish_by_id(fish_id: String) -> Fish:
	if _sim == null or fish_id == "":
		return null
	for f in _sim.fish:
		if is_instance_valid(f) and f is Fish and String(f.id) == fish_id:
			return f
	return null


func _maybe_show_sentience_intro() -> void:
	if not _voice_ui_enabled():
		return
	if bool(OnboardingLegibility.global_pref("sentience_north_star_seen", false)):
		_maybe_show_mind_upgrade_toast()
		return
	call_deferred("_show_sentience_north_star_modal")


func _maybe_show_mind_upgrade_toast() -> void:
	var seen_ver: int = int(OnboardingLegibility.global_pref("mind_system_version_seen", 0))
	if seen_ver >= MindNarrator.MIND_SYSTEM_VERSION:
		return
	OnboardingLegibility.set_global_pref("mind_system_version_seen",
			MindNarrator.MIND_SYSTEM_VERSION)
	var msg: String = MindNarrator.mind_upgrade_message(seen_ver,
			MindNarrator.MIND_SYSTEM_VERSION)
	if msg != "" and has_method("push_notification"):
		_push_notification("mind_upgrade", "info", "The tank", msg, false)


func _show_sentience_north_star_modal() -> void:
	queue_intro_dialog("guardian_intro", func() -> Control:
		_show_sentience_north_star_now()
		return _guardian_consent_layer)


func _show_sentience_north_star_now() -> void:
	if _guardian_consent_layer != null and is_instance_valid(_guardian_consent_layer):
		return
	var modal_root := PanelTheme.make_modal_root(self, PanelTheme.Z_GUARDIAN)
	var backdrop: Control = modal_root["overlay"]
	_guardian_consent_layer = backdrop
	var modal: PanelContainer = GuardianMindOnboarding.open_in(backdrop,
			GuardianMindOnboarding.Mode.NORTH_STAR)
	modal.closed.connect(func(_accepted: bool) -> void:
		OnboardingLegibility.set_global_pref("sentience_north_star_seen", true)
		if is_instance_valid(backdrop):
			backdrop.queue_free()
		_guardian_consent_layer = null
		_handoff_bundled_info_after_north_star()
		_maybe_show_mind_upgrade_toast())


func _handoff_bundled_info_after_north_star() -> void:
	# Cancel a deferred BUNDLED_INFO prompt — north star covered the philosophy,
	# but Enable vs template still needs a real choice (never auto-load).
	if _comms_pending_consent != null and not bool(_comms_pending_consent):
		_comms_pending_consent = null
	var take_handoff: bool = _guardian_bundled_via_north_star
	_guardian_bundled_via_north_star = false
	if not take_handoff:
		return
	var cfg := AppServices.tank_config()
	if cfg != null and bool(cfg.guardian_mind_info_seen):
		return
	# north_star_seen is already true → fold guard in _show_guardian_consent_modal
	# will not re-defer; player gets Enable / Not now.
	_show_guardian_consent_modal(false)


func _on_fish_voiced_wake(f: Fish) -> void:
	if f == null or not is_instance_valid(f):
		return
	var nm: String = _creature_display_name(f)
	if _onboarding != null and _onboarding.has_method("show_voiced_wake"):
		_onboarding.show_voiced_wake(nm)
	elif has_method("push_notification"):
		_push_notification("voiced_wake", "info", nm,
				"This fish thinks aloud now — follow or tap to overhear.", false)


func _build_follow_thought_ui() -> void:
	if _follow_thought_strip != null:
		return
	_follow_thought_strip = PanelContainer.new()
	_follow_thought_strip.name = "FollowThoughtStrip"
	_follow_thought_strip.visible = false
	_follow_thought_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_follow_thought_strip.z_index = 97
	# Anchored to the bottom: let content (history lines) grow the panel UP
	# instead of pushing it off-screen.
	_follow_thought_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style: StyleBoxFlat = PanelTheme.make_toast_style(Color(0.42, 0.62, 0.88, 0.55))
	style.bg_color.a = 0.98
	_follow_thought_strip.add_theme_stylebox_override("panel", style)
	add_child(_follow_thought_strip)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_follow_thought_strip.add_child(vb)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(heading)
	_follow_thought_strip_name = Label.new()
	_follow_thought_strip_name.text = ""
	PanelTheme.as_serif_italic(_follow_thought_strip_name, PanelTheme.SIZE_CAPTION)
	_follow_thought_strip_name.add_theme_color_override("font_color", Color8(255, 215, 130))
	_follow_thought_strip_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_follow_thought_strip_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_follow_thought_strip_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(_follow_thought_strip_name)
	_chat_topics = MenuButton.new()
	_chat_topics.text = tr("Ask…")
	_chat_topics.tooltip_text = tr("Choose a question about this tank. Edit it before sending.")
	PanelTheme.style_compact_tool_button(_chat_topics)
	_chat_topics.focus_mode = Control.FOCUS_ALL
	_chat_topics.flat = true
	_chat_topics.custom_minimum_size.y = 0
	_chat_topics.add_theme_color_override("font_color", Color8(255, 215, 145))
	var topic_list := _chat_topics.get_popup()
	topic_list.add_theme_font_override("font", PanelTheme.FONT_SANS)
	topic_list.add_theme_font_size_override("font_size", PanelTheme.SIZE_CAPTION)
	topic_list.add_theme_constant_override("v_separation", 10)
	topic_list.add_theme_stylebox_override("panel", PanelTheme.make_toast_style(Color8(114, 160, 174)))
	topic_list.about_to_popup.connect(_prepare_tank_topics)
	topic_list.index_pressed.connect(_select_tank_topic)
	heading.add_child(_chat_topics)
	_chat_switch = Button.new()
	PanelTheme.style_compact_tool_button(_chat_switch)
	_chat_switch.focus_mode = Control.FOCUS_ALL
	_chat_switch.flat = true
	_chat_switch.custom_minimum_size.y = 0
	_chat_switch.pressed.connect(_on_chat_switch)
	heading.add_child(_chat_switch)
	_follow_name_rule = ColorRect.new()
	_follow_name_rule.custom_minimum_size = Vector2(72, 1)
	_follow_name_rule.color = Color(1.0, 0.84, 0.45, 0.85)
	_follow_name_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_follow_name_rule)
	_follow_thought_strip_body = Label.new()
	_follow_thought_strip_body.text = ""
	_follow_thought_strip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PanelTheme.as_serif_italic(_follow_thought_strip_body, PanelTheme.SIZE_BODY)
	_follow_thought_strip_body.add_theme_color_override("font_color", Color8(220, 232, 248))
	_follow_thought_strip_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keeper_history_label = Label.new()
	_keeper_history_label.text = ""
	_keeper_history_label.visible = false
	_keeper_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PanelTheme.as_serif_italic(_keeper_history_label, PanelTheme.SIZE_CAPTION)
	_keeper_history_label.add_theme_color_override("font_color", Color8(170, 190, 205))
	_keeper_history_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Only the transcript scrolls. Tools and composer stay within reach even
	# when the final answer wraps or the HUD has little room above the dock.
	_chat_scroll = ScrollContainer.new()
	_chat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_chat_scroll)
	var transcript := VBoxContainer.new()
	transcript.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	transcript.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_scroll.add_child(transcript)
	transcript.add_child(_keeper_history_label)
	transcript.add_child(_follow_thought_strip_body)
	_chat_scroll.get_v_scroll_bar().changed.connect(_scroll_chat_to_end)
	_chat = KeeperChat.new()
	add_child(_chat)
	_chat.finished.connect(_on_chat_finished)
	_chat.observation.connect(_on_tank_observation)
	_chat_actions = HBoxContainer.new()
	_chat_actions.add_theme_constant_override("separation", 5)
	_chat_actions.visible = false
	vb.add_child(_chat_actions)
	_chat_compose = HBoxContainer.new()
	vb.add_child(_chat_compose)
	_keeper_say_edit = LineEdit.new()
	_keeper_say_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keeper_say_edit.placeholder_text = "say something… (Enter to send)"
	_keeper_say_edit.tooltip_text = tr("Chat with the tank or follow a fish to talk privately. Replies use the local Guardian model. Enter sends and Esc clears.")
	_keeper_say_edit.max_length = 120
	# Stay in the box after Enter so a conversation can continue (4.4+).
	if "keep_editing_on_text_submit" in _keeper_say_edit:
		_keeper_say_edit.set("keep_editing_on_text_submit", true)
	_keeper_say_edit.visible = false
	_keeper_say_edit.text_submitted.connect(_on_keeper_say_submitted)
	_keeper_say_edit.text_changed.connect(func(value: String) -> void:
		if _chat_recipient == 0 and value.strip_edges().is_empty():
			_tank_draft_explicit = false)
	_keeper_say_edit.focus_entered.connect(_offer_chat_openers)
	_keeper_say_edit.focus_exited.connect(_on_keeper_say_focus_exited)
	PanelTheme.as_sans(_keeper_say_edit, PanelTheme.SIZE_BODY)
	_chat_compose.add_child(_keeper_say_edit)
	_chat_send = Button.new()
	_chat_send.text = tr("Send")
	PanelTheme.style_compact_tool_button(_chat_send, true)
	_chat_send.focus_mode = Control.FOCUS_ALL
	_chat_send.pressed.connect(_on_chat_send)
	_chat_compose.add_child(_chat_send)
	_keeper_say_edit.visibility_changed.connect(func() -> void:
		_chat_topics.visible = _keeper_say_edit.visible and _chat_recipient == 0
		_chat_switch.visible = _keeper_say_edit.visible
		_chat_send.visible = _keeper_say_edit.visible)
	_chat_switch.visible = false
	_switch_chat_recipient(_follow_target as Fish)
	_chat_send.visible = false
	_keeper_ack_label = Label.new()
	_keeper_ack_label.text = ""
	_keeper_ack_label.visible = false
	_keeper_ack_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PanelTheme.as_serif_italic(_keeper_ack_label, PanelTheme.SIZE_CAPTION)
	_keeper_ack_label.add_theme_color_override("font_color", Color8(168, 208, 190))
	_keeper_ack_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_keeper_ack_label)


func _on_keeper_say_submitted(text: String) -> void:
	_submit_keeper_line(text)


func _on_keeper_say_focus_exited() -> void:
	# Clicking away keeps the draft — it used to submit half-typed text.
	if _keeper_say_edit == null:
		return
	_pump_notification_toast_queue()


# Drafts live only in this scene. Instance IDs distinguish even two fish with
# identical names. Switching away from a pending answer also cancels that job.
func _switch_chat_recipient(fish: Fish) -> void:
	if _chat_switch == null:
		return
	_chat_topics.visible = fish == null and _keeper_say_edit.visible
	_chat_topics.get_popup().hide()
	_chat_switch.text = tr("Talk to tank") if fish != null else tr("Residents")
	_chat_switch.tooltip_text = tr("Stop following and talk to the tank.") if fish != null \
			else tr("Choose a resident to talk to.")
	var next := fish.get_instance_id() if fish != null else 0
	if next == _chat_recipient:
		return
	if not _keeper_say_edit.text.is_empty():
		_chat_drafts[_chat_recipient] = _keeper_say_edit.text
		if _chat_drafts.size() > 16:
			_chat_drafts.erase(_chat_drafts.keys().front())
	_chat_recipient = next
	_keeper_say_edit.text = _chat_drafts.get(next, "")
	if next == 0 and _keeper_say_edit.text.is_empty():
		_tank_draft_explicit = false
	_keeper_say_edit.caret_column = _keeper_say_edit.text.length()
	_chat_drafts.erase(next)
	_chat_prompt = ""
	_follow_name_rule.color = Color8(185, 156, 90) if fish == null else fish.base_color


func _tank_chat_name() -> String:
	if _chat_tank_name.is_empty():
		# Slot metadata lives on disk. Read it once per tank scene.
		var label := _active_tank_label().replace("\n", " ").replace("\r", " ").strip_edges()
		_chat_tank_name = tr("The tank") if label in ["", "Tank", "New tank"] else label.left(26)
	return _chat_tank_name


func _prepare_tank_topics() -> void:
	var popup := _chat_topics.get_popup()
	popup.clear()
	if _sim == null or _chat_recipient != 0:
		return
	var labels := TankTopics.choices(_sim, ChatActions.resident_types(_sim))
	for label in labels:
		popup.add_item(tr(TankTopics.QUESTIONS[label]))


func _select_tank_topic(index: int) -> void:
	var popup := _chat_topics.get_popup()
	if _chat_recipient == 0 and index >= 0 and index < popup.item_count:
		_fill_chat_draft(popup.get_item_text(index))


func _on_chat_switch() -> void:
	if is_instance_valid(_follow_target) and _follow_target is Fish:
		clear_follow()
		_tick_tank_channel()
		# A keyboard shortcut or tap can keep focus in the editor across
		# the handoff. Restore the conversation even without focus_entered.
		_restore_chat_history(null)
		if _keeper_say_available():
			_keeper_say_edit.grab_focus()
	else:
		if not PanelTheme.is_panel_open(_residents_panel):
			_toggle_residents_panel()
		(_residents_panel as ResidentsPanel).show_group(ResidentsPanel.Filter.ALL)


func _restore_chat_history(fish: Fish) -> void:
	if not _keeper_history.is_empty() or _chat.pending:
		return
	var name_tag := _creature_display_name(fish) if fish != null else _tank_chat_name()
	for entry in KeeperChat.history_for(_sim, fish).slice(-KEEPER_HISTORY_SHOWN):
		_keeper_history.append({"who": "you → " + name_tag if entry.role == "user" else name_tag,
				"text": entry.text})
	_refresh_keeper_history()


# Suggestions fill the editor. They never send on behalf of the keeper.
func _offer_chat_openers() -> void:
	_chat.cancel_observation()
	_restore_chat_history(_follow_target as Fish if is_instance_valid(_follow_target) else null)
	if _chat.pending or _chat_actions.visible or _chat_last_line != "" \
			or _keeper_question_placeholder() != "" or not _keeper_say_edit.text.is_empty():
		return
	var items: Array = []
	if is_instance_valid(_follow_target) and _follow_target is Fish:
		items.append(_draft_chip("Mood", "How are you feeling?"))
		items.append(_draft_chip("Friends", "Who is your friend?"))
		items.append(_draft_chip("Dreams", "What did you dream about?"))
	else:
		for label in TankTopics.choices(_sim, ChatActions.resident_types(_sim)).slice(0, ChatActions.MAX_BUTTONS):
			items.append(_draft_chip(label, TankTopics.QUESTIONS[label]))
	_set_chat_actions(items)


func _draft_chip(label: String, question: String) -> Dictionary:
	return {"id": "draft", "label": tr(label) + "?", "tooltip": tr(question)}


func _fill_chat_draft(question: String) -> void:
	if _keeper_say_edit.text.is_empty():
		_keeper_say_edit.text = question
		_keeper_say_edit.caret_column = question.length()
		if _chat_recipient == 0:
			_tank_draft_explicit = true
	else:
		_show_keeper_ack(tr("Send or clear your draft first."))
	_keeper_say_edit.grab_focus()


func _reply_tools(line: String, fish: Fish) -> void:
	if fish == null and _chat_prompt != "" and _chat.personal_turn:
		# The keeper talking about feeling tired isn't a cue to open a
		# resident's stats or change the light schedule.
		_set_chat_actions([_draft_chip("And you", TankTopics.QUESTIONS.Mood),
				_draft_chip("Watch", TankTopics.QUESTIONS.Watch)])
		return
	var tools := ChatActions.for_exchange(_chat_prompt, line, _sim, fish, _chat.about_id if _chat_prompt != "" else "")
	if fish == null:
		var topics := TankTopics.choices(_sim, ChatActions.resident_types(_sim), tools, _chat_prompt, line)
		for label in topics.slice(0, mini(2, ChatActions.MAX_BUTTONS - tools.size())):
			tools.append(_draft_chip(label, TankTopics.QUESTIONS[label]))
		_set_chat_actions(tools)
		return
	if tools.size() < ChatActions.MAX_BUTTONS:
		var ids := tools.map(func(tool: Dictionary): return tool.id)
		if "water" in ids:
			tools.append(_draft_chip("Breathing", "How does it feel to breathe now?"))
		elif "light" in ids:
			tools.append(_draft_chip("Rest", "Do you feel like resting?"))
		elif "plant" in ids:
			tools.append(_draft_chip("Surface", "What can you see at the surface?"))
		elif "surface" in ids:
			tools.append(_draft_chip("Light", "How do the lights feel?"))
		elif "mind" in ids:
			tools.append(_draft_chip("Thoughts", "What are you thinking about?"))
		elif "residents" in ids:
			tools.append(_draft_chip("Friends", "Who is your friend?"))
		elif "chronicle" in ids:
			tools.append(_draft_chip("Now", "Has anything changed since we last spoke?"))
		else:
			tools.append(_draft_chip("More", "What else have you noticed?"))
		# Do not invite a loop if the keeper just used this question.
		if tools.back().tooltip == _chat_prompt:
			tools[-1] = _draft_chip("Now", "Has anything changed since we last spoke?") \
					if not _chat_prompt.begins_with("Has anything changed") else _draft_chip("Mood", "How are you feeling?")
	_set_chat_actions(tools)


func _on_chat_send() -> void:
	if _chat.pending:
		_chat.cancel()
		var speaker := _follow_target as Fish if is_instance_valid(_follow_target) else null
		_on_chat_finished(speaker, "", tr("Stopped. Your draft is ready to edit."))
	else:
		_submit_keeper_line(_keeper_say_edit.text)
	_keeper_say_edit.grab_focus()


func _chat_active() -> bool:
	return _chat != null and (_chat.pending or Time.get_ticks_msec() < _chat_until_ms
			or _keeper_input_active() or _chat_topics.get_popup().visible)


func _submit_keeper_line(raw: String) -> void:
	var line := raw.strip_edges()
	if line == "" or _chat == null or _sim == null:
		return
	if _chat.pending:
		_show_keeper_ack(tr("Waiting for a reply. Your next message is still in the box."))
		return
	var fish := _follow_target as Fish if is_instance_valid(_follow_target) else null
	var question: Dictionary = {}
	# Keep a chosen tank topic addressed to the tank, even if the keeper
	# edits it or a fish asks a question before they press Send.
	if not (_chat_recipient == 0 and _tank_draft_explicit) and _keeper_question_placeholder() != "":
		question = KeeperInput.pending_fish_question(_sim)
		if not question.get("collective", false):
			fish = _fish_by_id(str(question.get("fish_id", "")))
			if fish != null and fish != _follow_target:
				_keeper_say_edit.text = ""
				_assign_creature_target(fish)
				_keeper_say_edit.text = line
	var issue := _chat.send(_sim, fish, line, question)
	if issue != "":
		_show_keeper_ack(issue)
		if issue.to_lower().contains("settings"):
			_set_chat_actions([{"id": "settings", "label": tr("AI settings"),
					"tooltip": tr("Check local model and voice options.")}])
		return
	_chat_prompt = line
	_chat_last_line = ""
	_keeper_say_edit.text = ""
	if _chat_recipient == 0:
		_tank_draft_explicit = false
	_keeper_last_spoke_ms = Time.get_ticks_msec()
	_chatter_gen += 1
	_follow_thought_tw_gen += 1
	_follow_thought_tw_full = ""
	_follow_thought_strip_body.text = ""
	_keeper_ack_label.visible = false
	_keeper_ack_t = 0.0
	var who := _creature_display_name(fish) if fish != null else _tank_chat_name()
	_follow_thought_strip_name.text = who + tr("  ·  thinking locally…")
	_chat_send.text = tr("Stop")
	_set_chat_actions([])
	_keeper_history_push("you → %s" % who, line)
	if fish != null:
		_pulse_creature_affect(fish)


func _on_chat_finished(fish: Fish, line: String, issue: String) -> void:
	_chat_send.text = tr("Send")
	_keeper_last_spoke_ms = Time.get_ticks_msec()
	_chat_until_ms = _keeper_last_spoke_ms + 30000
	_refresh_keeper_question_placeholder()
	var who := _creature_display_name(fish) if is_instance_valid(fish) else _tank_chat_name()
	_follow_thought_strip_name.text = who
	if issue != "":
		if _keeper_say_edit.text.is_empty():
			_keeper_say_edit.text = _chat_prompt
			_keeper_say_edit.caret_column = _chat_prompt.length()
			if _chat_recipient == 0:
				_tank_draft_explicit = true
		_show_keeper_ack(issue)
		return
	_chat_last_line = line
	_follow_thought_strip_name.text = who + tr("  ·  on device")
	_follow_thought_tw_gen += 1
	_follow_thought_tw_full = line
	_follow_thought_tw_idx = line.length()
	_follow_thought_strip_body.text = line
	_follow_thought_strip_body.visible = true
	_keeper_ack_t = 0.0
	_keeper_ack_label.text = ""
	_keeper_ack_label.visible = false
	_keeper_history_push(who, line)
	_reply_tools(line, fish)
	var audio := get_node_or_null("AmbientAudio")
	if fish != null:
		_pulse_creature_affect(fish)
		if audio != null and audio.has_method("on_fish_thought"):
			audio.on_fish_thought(fish, line, true)
	elif audio != null and audio.has_method("play_tank_voice"):
		audio.play_tank_voice(line)


func _set_chat_actions(items: Array) -> void:
	for old in _chat_actions.get_children():
		_chat_actions.remove_child(old)
		old.queue_free()
	for item in items:
		var button := Button.new()
		button.text = item.label
		button.tooltip_text = item.tooltip
		PanelTheme.style_compact_tool_button(button)
		button.focus_mode = Control.FOCUS_ALL
		button.clip_text = true
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if item.id == "draft":
			button.add_theme_color_override("font_color", Color8(255, 215, 145))
			button.set_meta("draft", true)
			button.pressed.connect(func(): _fill_chat_draft(button.tooltip_text))
		else:
			button.add_theme_color_override("font_color", Color8(160, 225, 210))
			button.pressed.connect(_on_chat_action.bind(item.id))
		_chat_actions.add_child(button)
	_chat_actions.visible = not items.is_empty()
	_layout_follow_thought_strip()


func _on_chat_action(id: String) -> void:
	if id == "settings":
		ui_open_side(UiPanelManager.SIDE_SETTINGS)
		if settings_panel != null:
			settings_panel.focus_settings_tab("ai")
		_set_chat_actions([])
		return
	if _chat_last_line == "" or _chat.pending or not _voice_ui_enabled():
		return
	var fish := _follow_target as Fish if is_instance_valid(_follow_target) else null
	var message := ChatActions.perform(self, id, fish)
	if _chat_last_line != "":
		_chat.last_action = message
		_show_keeper_ack(message)
		# Browsing a roster or checking readings leaves the suggestions
		# intact. Offer a comparison after opening a care control.
		if id != "light" and not id.begins_with("food:"):
			return
		var draft: Button
		for chip: Button in _chat_actions.get_children():
			if chip.get_meta("draft", false):
				if chip.tooltip_text in [tr(TankTopics.QUESTIONS.Changes), tr("Has anything changed since we last spoke?")]:
					return
				draft = chip
		if draft != null:
			draft.text = tr("Now?")
			draft.tooltip_text = tr("Has anything changed since we last spoke?")
			_layout_follow_thought_strip()


# Tank speaks first when something important happened and the keeper has
# been quiet (rate limits + voice-off live in TankDialogue / TankMind).
func _tick_tank_initiative(dt: float) -> void:
	_tank_initiative_cd -= dt
	if _tank_initiative_cd > 0.0:
		return
	_tank_initiative_cd = TANK_INITIATIVE_POLL_S
	if _sim == null or not _sim_ready_for_voice():
		return
	var quiet_s: float = float(Time.get_ticks_msec() - _keeper_last_spoke_ms) / 1000.0
	var now_s: float = float(Time.get_ticks_msec()) / 1000.0
	var tm := _TankMindScript.ensure(_sim)
	var state := _TankMindScript.keeper_state(_sim)
	var service := AppServices.guardian_llm()
	if _chat == null or _chat_recipient != 0 or not _tank_channel_available() \
			or _keeper_question_placeholder() != "" or not _keeper_say_edit.text.is_empty() \
			or service == null or not service.is_ready() or service.chat_unavailable_reason() != "":
		# Keep the diff current and let promises resolve even without a voice.
		_TankDialogueScript.observe(_sim, tm, _tank_initiative_rt, state, now_s)
		return
	var event := _TankDialogueScript.maybe_initiate(_sim, tm, _tank_initiative_rt, state,
			quiet_s, now_s, _TankMindScript.enabled(), _hud_idle_seconds < KEEPER_PRESENT_IDLE_S, true)
	if not event.is_empty():
		event.index = _tank_initiative_rt.get("count", 0)
		_chat.notice(_sim, event)


func _on_tank_observation(line: String, context: Dictionary) -> void:
	if _chat_active() or _chat_recipient != 0 or not _tank_channel_available() \
			or _keeper_question_placeholder() != "" or not _keeper_say_edit.text.is_empty() \
			or not _keeper_say_available():
		return
	if context.notice == "o2_low" and _sim.dissolved_o2 >= 0.5:
		return
	_chat.remember_observation(_sim, line, context)
	_keeper_history_push(_tank_chat_name(), line)
	_show_tank_voice(line)
	_follow_thought_strip_name.text = _tank_chat_name() + tr("  ·  on device")
	_chat_prompt = ""
	_chat_last_line = line
	_chat_until_ms = Time.get_ticks_msec() + 30000
	_reply_tools(line, null)


# --- Fish ask the keeper -------------------------------------------------------
#
# A curious fish (rarely the whole tank) asks something grounded in its world.
# Shown as "? Pip asks: …" in the strip/log with a faint "?" over the fish;
# the keeper's next line (Enter focuses the box) is read as the answer.

func _tick_keeper_questions(dt: float) -> void:
	_keeper_question_cd -= dt
	if _keeper_question_cd > 0.0:
		return
	_keeper_question_cd = KEEPER_QUESTION_POLL_S
	if _sim == null or not _sim_ready_for_voice():
		return
	var now_ms: int = Time.get_ticks_msec()
	var busy: bool = _chat_active()
	if _keeper_say_edit != null and _keeper_say_edit.has_focus() \
			and _keeper_say_edit.text.strip_edges() != "":
		busy = true
	if is_instance_valid(_follow_target) and _follow_target is Fish \
			and MindConversation.session_active(_follow_target as Fish):
		busy = true
	var quiet_s: float = float(now_ms - _keeper_last_spoke_ms) / 1000.0
	var present: bool = _hud_idle_seconds < KEEPER_QUESTION_PRESENT_S or KeeperInput.gaze_seconds > 2.0
	var out: Dictionary = KeeperInput.maybe_fish_question(_sim, _keeper_question_rt, quiet_s, present,
			busy, _voice_ui_enabled())
	if out.is_empty() or not _voice_ui_enabled():
		return
	if bool(out.get("fade", false)):
		_keeper_history_push(str(out.get("name", "")), str(out.get("line", "…never mind")))
		_refresh_keeper_question_placeholder()
		return
	var line: String = str(out.get("line", ""))
	if line == "":
		return
	var nm: String = str(out.get("name", ""))
	var f: Fish = _fish_by_id(str(out.get("fish_id", "")))
	if bool(out.get("recall", false)):
		_present_keeper_question_line(nm, line, f, false)
		return
	var who: String = "? the tank asks" if bool(out.get("collective", false)) else "? %s asks" % nm
	_present_keeper_question_line(who, line, f, true)
	_refresh_keeper_question_placeholder()


func _present_keeper_question_line(who: String, line: String, f: Fish, is_question: bool) -> void:
	_dismiss_chat_actions()
	_keeper_history_push(who, line)
	var tank_strip: bool = _follow_target == null and _tank_channel_available()
	var following_asker: bool = f != null and _follow_target == f
	if tank_strip or following_asker:
		if _follow_thought_strip == null:
			_build_follow_thought_ui()
		_follow_thought_strip_name.text = who.trim_prefix("? ")
		_follow_thought_tw_full = line
		_follow_thought_tw_idx = 0
		_follow_thought_tw_gen += 1
		var gen: int = _follow_thought_tw_gen
		_follow_thought_strip_body.text = ""
		_follow_thought_strip_body.visible = true
		_follow_thought_strip.visible = true
		_refresh_keeper_history()
		_follow_thought_typewriter_step(gen)
	elif has_method("push_notification"):
		_push_notification("fish_thought", "info", who.trim_prefix("? "), line, false)
	var audio := get_node_or_null("AmbientAudio")
	if f != null:
		_pulse_creature_affect(f)
		if is_question:
			_float_question_glyph(f)
		if audio != null and audio.has_method("on_fish_thought"):
			audio.on_fish_thought(f, line, true)
	elif audio != null and audio.has_method("play_tank_voice"):
		audio.play_tank_voice(line)


# A faint "?" over the asking fish while it waits.
func _float_question_glyph(f: Fish) -> void:
	if f == null or not is_instance_valid(f):
		return
	var lbl := Label3D.new()
	lbl.text = "?"
	lbl.font = PanelTheme.FONT_SERIF_ITALIC
	lbl.font_size = 28
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.fixed_size = true
	lbl.pixel_size = 0.0009
	lbl.modulate = Color(0.86, 0.9, 0.78, 0.0)
	PanelTheme.apply_hud_label3d_outline(lbl)
	lbl.position = Vector3(0.0, 0.55, 0.0)
	f.add_child(lbl)
	var tw := lbl.create_tween()
	tw.tween_property(lbl, "modulate:a", 0.7, 0.4)
	tw.tween_interval(6.0)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.2)
	tw.tween_callback(lbl.queue_free)


func _keeper_question_placeholder() -> String:
	if _sim == null:
		return ""
	var q: Dictionary = KeeperInput.pending_fish_question(_sim)
	if q.is_empty():
		return ""
	# Following another fish: the line goes to that fish, not the asker.
	if is_instance_valid(_follow_target) and _follow_target is Fish \
			and (bool(q.get("collective", false)) or String((_follow_target as Fish).id) != str(q.get("fish_id", ""))):
		return ""
	return KeeperCare.placeholder_for_question(q)


func _refresh_keeper_question_placeholder() -> void:
	if _keeper_say_edit == null or not _keeper_say_edit.visible:
		return
	var q_hint: String = _keeper_question_placeholder()
	if q_hint != "":
		_keeper_say_edit.placeholder_text = q_hint
	elif is_instance_valid(_follow_target) and _follow_target is Fish:
		_keeper_say_edit.placeholder_text = KeeperCare.placeholder_for_fish(_follow_target as Fish, _sim)
	else:
		_keeper_say_edit.placeholder_text = KeeperCare.placeholder_for_tank(_sim)


func _sim_ready_for_voice() -> bool:
	return not _immersive_mode and not _aquascape.is_active and not _timelapse_active


# Overheard chatter: with the keeper silent, two visible nearby fish sometimes
# trade 2–3 lines about what they actually share (hunger, a chase, a newborn,
# a loss, the light turning). Shown as dim italic text floating over each
# fish plus a "~" line in the strip log — never a toast.
func _tick_overheard_chatter(dt: float) -> void:
	_chatter_cd -= dt
	if _chatter_cd > 0.0:
		return
	_chatter_cd = CHATTER_POLL_S
	if _sim == null or not _sim_ready_for_voice():
		return
	var cfg := _cfg()
	var voice_on: bool = _voice_ui_enabled() and (cfg == null
			or not cfg.has_method("effective_fish_thought_voice_enabled")
			or bool(cfg.effective_fish_thought_voice_enabled()))
	var now_ms: int = Time.get_ticks_msec()
	var busy: bool = _chat_active()
	if _keeper_say_edit != null and _keeper_say_edit.has_focus() \
			and _keeper_say_edit.text.strip_edges() != "":
		busy = true
	if is_instance_valid(_follow_target) and _follow_target is Fish \
			and MindConversation.session_active(_follow_target as Fish):
		busy = true
	var cam: Camera3D = sub_viewport.get_camera_3d() if sub_viewport != null else null
	var seen: Array = []
	if cam != null and _sim.get("fish") is Array:
		for c in _sim.fish:
			if is_instance_valid(c) and c is Fish and cam.is_position_in_frustum((c as Fish).global_position):
				seen.append(c)
	var quiet_s: float = float(now_ms - _keeper_last_spoke_ms) / 1000.0
	var out: Dictionary = _TankDialogueScript.maybe_chatter(_sim, _chatter_rt, seen, quiet_s, busy,
			float(now_ms) / 1000.0, voice_on and _TankMindScript.enabled())
	if out.is_empty():
		return
	var gen: int = _chatter_gen
	var tree := get_tree()
	var lines: Array = out.get("lines", []) as Array
	for i in lines.size():
		var entry: Dictionary = lines[i]
		if i == 0 or tree == null:
			_present_chatter_line(entry, gen)
		else:
			tree.create_timer(CHATTER_LINE_STEP_S * float(i)).timeout.connect(func() -> void:
				_present_chatter_line(entry, gen), CONNECT_ONE_SHOT)


func _present_chatter_line(entry: Dictionary, gen: int) -> void:
	# The keeper spoke since this exchange began: the fish fall quiet.
	if gen != _chatter_gen or not _voice_ui_enabled() or not _sim_ready_for_voice():
		return
	var f: Fish = _fish_by_id(str(entry.get("fish_id", "")))
	var line: String = str(entry.get("line", "")).strip_edges()
	if f == null or line == "":
		return
	_keeper_history_push("~ %s → %s" % [str(entry.get("name", "")), str(entry.get("to", ""))], line)
	var lbl := Label3D.new()
	lbl.text = line
	lbl.font = PanelTheme.FONT_SERIF_ITALIC
	lbl.font_size = 20
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.fixed_size = true
	lbl.pixel_size = 0.0009
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.width = 360.0
	lbl.modulate = Color(0.8, 0.88, 0.84, 0.0)
	PanelTheme.apply_hud_label3d_outline(lbl)
	lbl.position = Vector3(0.0, 0.62, 0.0)
	f.add_child(lbl)
	var hold: float = 2.2 + float(line.length()) * 0.03
	var tw := lbl.create_tween()
	tw.tween_property(lbl, "modulate:a", 0.62, 0.45)
	tw.tween_interval(hold)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.8)
	tw.tween_callback(lbl.queue_free)
	var audio := get_node_or_null("AmbientAudio")
	if audio != null and audio.has_method("on_fish_thought"):
		audio.on_fish_thought(f, line, false)


func _show_tank_voice(line: String) -> void:
	if _chat_active():
		return
	_dismiss_chat_actions()
	if _follow_thought_strip == null:
		_build_follow_thought_ui()
	_follow_thought_strip_name.text = _tank_chat_name()
	_follow_thought_tw_full = line.strip_edges()
	_follow_thought_tw_idx = 0
	_follow_thought_tw_gen += 1
	var gen: int = _follow_thought_tw_gen
	_follow_thought_strip_body.text = ""
	_follow_thought_strip_body.visible = true
	_follow_thought_strip.visible = true
	_refresh_keeper_history()
	_follow_thought_typewriter_step(gen)
	var audio := get_node_or_null("AmbientAudio")
	if audio != null and audio.has_method("play_tank_voice"):
		audio.play_tank_voice(line)


func _keeper_history_push(who: String, text: String) -> void:
	var t: String = text.strip_edges().substr(0, 240)
	if t == "":
		return
	if not _keeper_history.is_empty():
		var last: Dictionary = _keeper_history[-1]
		if str(last.get("who", "")) == who and str(last.get("text", "")) == t:
			return
	_keeper_history.append({"who": who, "text": t})
	while _keeper_history.size() > KEEPER_HISTORY_MAX:
		_keeper_history.pop_front()
	_refresh_keeper_history()


func _scroll_chat_to_end() -> void:
	_chat_scroll.scroll_vertical = int(_chat_scroll.get_v_scroll_bar().max_value)


func _refresh_keeper_history() -> void:
	if _keeper_history_label == null:
		return
	# The line currently typing in the body is not repeated in the log.
	var live: String = _follow_thought_tw_full.strip_edges()
	var lines: PackedStringArray = PackedStringArray()
	for i in range(_keeper_history.size() - 1, -1, -1):
		var e: Dictionary = _keeper_history[i]
		var txt: String = str(e.get("text", ""))
		var who := str(e.get("who", ""))
		if i == _keeper_history.size() - 1 and live != "" and txt == live and not who.begins_with("you →"):
			continue
		lines.insert(0, "%s: %s" % [tr("You") if who.begins_with("you →") else who, txt])
		if lines.size() >= KEEPER_HISTORY_SHOWN:
			break
	_keeper_history_label.text = "\n".join(lines)
	_keeper_history_label.visible = not lines.is_empty()
	_layout_follow_thought_strip()


func _tank_channel_available() -> bool:
	return _sim != null and _voice_ui_enabled() and KeeperInput.ears_enabled() \
			and not _immersive_mode and not _photo_framing and not _aquascape.is_active and not _timelapse_active


func _keeper_say_available() -> bool:
	return _keeper_say_edit != null and is_instance_valid(_keeper_say_edit) \
			and _keeper_say_edit.is_visible_in_tree()


func _show_keeper_you_said(text: String) -> void:
	_show_keeper_ack(text)


func _show_keeper_ack(text: String) -> void:
	if _keeper_ack_label == null:
		return
	var trimmed: String = text.strip_edges()
	if trimmed == "":
		return
	_keeper_ack_label.text = trimmed
	_keeper_ack_label.visible = true
	_keeper_ack_t = 6.5
	_layout_follow_thought_strip()


func _tick_keeper_input(dt: float) -> void:
	if not _chat_active():
		_tick_tank_initiative(dt)
		_tick_overheard_chatter(dt)
		_tick_keeper_questions(dt)
	elif not KeeperInput.ears_enabled():
		_clear_follow_thought_ui()
	if _keeper_ack_t > 0.0:
		_keeper_ack_t = maxf(0.0, _keeper_ack_t - dt)
		if _keeper_ack_t <= 0.0 and _keeper_ack_label != null:
			_keeper_ack_label.visible = false
			_keeper_ack_label.text = ""
			_layout_follow_thought_strip()
	if _follow_target == null or not is_instance_valid(_follow_target) or not (_follow_target is Fish):
		_tick_tank_channel()
		return
	var f: Fish = _follow_target as Fish
	if _keeper_say_edit != null:
		_keeper_say_edit.visible = KeeperInput.ears_enabled() and _voice_ui_enabled()
		if _keeper_say_edit.visible:
			var q_hint: String = _keeper_question_placeholder()
			_keeper_say_edit.placeholder_text = q_hint if q_hint != "" \
					else KeeperCare.placeholder_for_fish(f, _sim)
			# The say box lives in the strip — keep it reachable before the
			# fish has had a first thought.
			if _follow_thought_strip != null and not _follow_thought_strip.visible \
					and not bool(_follow_thought_strip.get_meta("_hidden_for_modal", false)):
				_follow_thought_strip.visible = true
				_follow_thought_strip.modulate.a = 1.0
				if _follow_thought_strip_name != null and _follow_thought_strip_name.text == "":
					_follow_thought_strip_name.text = _creature_display_name(f)
				_layout_follow_thought_strip()
	if _follow_thought_strip_body != null:
		_follow_thought_strip_body.visible = _follow_thought_strip_body.text != ""
	var cam_still: bool = false
	if _follow_mode == FollowMode.CINEMATIC:
		cam_still = target.distance_squared_to(_keeper_cam_prev) < 0.0004
		_keeper_cam_prev = target
	KeeperInput.tick_gaze(f, dt, cam_still)
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var cursor_speed: float = mouse.distance_to(_keeper_cursor_prev) / maxf(dt, 0.001)
	_keeper_cursor_prev = mouse
	var cam: Camera3D = sub_viewport.get_camera_3d() if sub_viewport != null else null
	if cam != null:
		var screen: Vector2 = cam.unproject_position(f.global_position)
		if mouse.distance_to(screen) < 72.0:
			KeeperInput.cursor_near_fish_id = str(f.id)
			KeeperInput.cursor_speed = cursor_speed
		elif KeeperInput.cursor_near_fish_id == str(f.id):
			KeeperInput.cursor_near_fish_id = ""
			KeeperInput.cursor_speed = 0.0


# No fish followed: the strip becomes the tank's say box.
func _tick_tank_channel() -> void:
	if _follow_thought_strip == null or _keeper_say_edit == null:
		return
	if _follow_thought_strip.get_meta("_hidden_for_modal", false):
		return
	if not _tank_channel_available():
		if _keeper_say_edit.visible:
			if _keeper_say_edit.has_focus():
				_keeper_say_edit.release_focus()
			_keeper_say_edit.visible = false
			_follow_thought_strip.visible = false
		return
	if not _keeper_say_edit.visible or not _follow_thought_strip.visible:
		_keeper_say_edit.visible = true
		_follow_thought_strip.visible = true
		_follow_thought_strip.modulate.a = 1.0
		_keeper_say_edit.placeholder_text = KeeperCare.placeholder_for_tank(_sim)
		_layout_follow_thought_strip()
	if _follow_thought_strip_name != null and _follow_thought_strip_name.text == "":
		_follow_thought_strip_name.text = _tank_chat_name()
	if _follow_thought_strip_body != null:
		_follow_thought_strip_body.visible = _follow_thought_strip_body.text != ""
	# Placeholder follows tank tier (or an open question); slow cadence.
	if Engine.get_process_frames() % 60 == 0:
		var q_hint: String = _keeper_question_placeholder()
		_keeper_say_edit.placeholder_text = q_hint if q_hint != "" \
				else KeeperCare.placeholder_for_tank(_sim)


func _layout_follow_thought_strip() -> void:
	_layout_follow_thought_strip_in(_ui_regions())


# The strip lives in the top of BOTTOM_LEFT_STACK (beside whichever left
# panel is open, above the toasts) and never grows past it. Its height is
# measured at its final width. The transcript can scroll within the available
# space without forcing the send button or actions outside the HUD.
func _layout_follow_thought_strip_in(regions: Dictionary) -> void:
	if _follow_thought_strip == null:
		return
	if _ui_panels != null and _ui_panels.is_region_open(HudLayout.CENTRE_MODAL):
		_hide_for_modal(_follow_thought_strip, true)
		return
	# Layout can run without `_relayout_bottom_stacks`; always clear a modal
	# hide here so the strip + keeper focus come back with the modal.
	_hide_for_modal(_follow_thought_strip, false)
	var area: Rect2 = _bottom_stack_rects(regions)["strip"]
	var vp: Vector2 = get_viewport().get_visible_rect().size
	# Follow handoff can layout while the old subject is already out of the tree
	# (`creature_removed` → follow next → thought strip). Skip unproject then.
	if camera != null and camera.is_inside_tree() \
			and _follow_target != null and is_instance_valid(_follow_target) \
			and _follow_target.is_inside_tree() \
			and not camera.is_position_behind(_follow_target.global_position):
		var subj_px: Vector2 = camera.unproject_position(_follow_target.global_position)
		if subj_px.x < vp.x * 0.4 and subj_px.y > vp.y * 0.42:
			area.position.x = maxf(area.position.x, vp.x - minf(area.size.x, 420.0) - 28.0)
	var strip_w: float = minf(area.size.x, clampf(vp.x * 0.38, 300.0, 420.0))
	var inner_w: float = maxf(40.0, strip_w - 28.0)
	var fixed_h: float = 20.0 + 8.0
	if _follow_thought_strip_name != null and _follow_thought_strip_name.text != "":
		fixed_h += maxf(_label_line_h(_follow_thought_strip_name), _chat_switch.get_combined_minimum_size().y) + 4.0
	if _keeper_say_edit != null and _keeper_say_edit.visible:
		fixed_h += maxf(34.0, _chat_compose.get_combined_minimum_size().y) + 4.0
	if _chat_actions != null and _chat_actions.visible:
		fixed_h += _chat_actions.get_combined_minimum_size().y + 4.0
	if _keeper_ack_label != null and _keeper_ack_label.visible:
		_keeper_ack_label.max_lines_visible = 2
		fixed_h += _label_text_h(_keeper_ack_label, inner_w, 2) + 4.0
	var text_h := 0.0
	if _keeper_history_label != null and _keeper_history_label.visible:
		text_h += _label_text_h(_keeper_history_label, inner_w - 12.0, 6) + 4.0
	if _follow_thought_strip_body != null and _follow_thought_strip_body.text != "":
		text_h += _label_text_h(_follow_thought_strip_body, inner_w - 12.0, 8)
	var strip_h := minf(area.size.y, maxf(92.0, fixed_h + minf(text_h, 150.0)))
	_chat_scroll.visible = text_h > 0.0
	# Short replies need small, left-aligned pills. Split a narrow row evenly
	# if its natural widths together would otherwise push it outside the HUD.
	if _chat_actions.visible:
		var chip_w := (inner_w + 5.0) / maxi(1, _chat_actions.get_child_count()) - 5.0
		for chip: Button in _chat_actions.get_children():
			var font := chip.get_theme_font("font")
			var width := font.get_string_size(chip.text, HORIZONTAL_ALIGNMENT_LEFT, -1, chip.get_theme_font_size("font_size")).x
			chip.custom_minimum_size.x = minf(chip_w, width + 24.0)
	_follow_thought_strip.z_index = PanelTheme.Z_STACK
	_follow_thought_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	HudLayout.place(_follow_thought_strip,
		Rect2(area.position.x, area.end.y - strip_h, strip_w, strip_h))


func _label_line_h(l: Label) -> float:
	var font: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	return font.get_height(fs) + float(l.get_theme_constant("line_spacing"))


# Wrapped height of a label's text at `width`, capped at `max_lines`.
func _label_text_h(l: Label, width: float, max_lines: int) -> float:
	if l.text == "":
		return 0.0
	var font: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	var line_h: float = _label_line_h(l)
	var sz: Vector2 = font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, width, fs)
	var lines: int = maxi(1, int(ceil(sz.y / maxf(1.0, font.get_height(fs)))))
	return float(mini(lines, max_lines)) * line_h


func _dismiss_chat_actions() -> void:
	_chat_last_line = ""
	if _chat_actions != null and _chat_actions.visible:
		_set_chat_actions([])


func _clear_follow_thought_ui() -> void:
	if _chat != null:
		_chat.cancel()
		_chat_send.text = tr("Send")
		_chat_until_ms = 0
		_dismiss_chat_actions()
		_keeper_history.clear()
		_keeper_history_label.text = ""
		_keeper_history_label.visible = false
	_follow_thought_tw_gen += 1
	_follow_thought_tw_full = ""
	_follow_thought_tw_idx = 0
	if _follow_thought_symbol != null and is_instance_valid(_follow_thought_symbol):
		_follow_thought_symbol.queue_free()
	_follow_thought_symbol = null
	if _follow_thought_strip != null:
		_follow_thought_strip.visible = false
		# Nothing to bring back when a modal closes.
		_follow_thought_strip.set_meta("_hidden_for_modal", false)
	if _follow_thought_strip_body != null:
		_follow_thought_strip_body.text = ""
	if _follow_thought_strip_name != null:
		_follow_thought_strip_name.text = ""
	if _keeper_ack_label != null:
		_keeper_ack_label.visible = false
		_keeper_ack_label.text = ""
	_keeper_ack_t = 0.0


func _ensure_follow_thought_symbol(speaker: Fish) -> void:
	if speaker == null or not is_instance_valid(speaker):
		return
	if _follow_thought_symbol != null and is_instance_valid(_follow_thought_symbol) \
			and _follow_thought_symbol.get_parent() == speaker:
		return
	if _follow_thought_symbol != null and is_instance_valid(_follow_thought_symbol):
		_follow_thought_symbol.queue_free()
	_follow_thought_symbol = Label3D.new()
	_follow_thought_symbol.text = "…"
	_follow_thought_symbol.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_follow_thought_symbol.fixed_size = true
	_follow_thought_symbol.pixel_size = 0.0018
	_follow_thought_symbol.modulate = Color(0.75, 0.88, 1.0, 0.85)
	PanelTheme.apply_hud_label3d_outline(_follow_thought_symbol)
	_follow_thought_symbol.position = Vector3(0.0, 0.78, 0.0)
	_follow_thought_symbol.font_size = 28
	speaker.add_child(_follow_thought_symbol)
	_follow_thought_symbol.visible = false


func _pulse_follow_thought_symbol() -> void:
	if _follow_thought_symbol == null or not is_instance_valid(_follow_thought_symbol):
		return
	_follow_thought_symbol.visible = true
	_follow_thought_symbol.modulate.a = 0.35
	var tw := create_tween()
	tw.tween_property(_follow_thought_symbol, "modulate:a", 0.92, 0.18)
	tw.tween_property(_follow_thought_symbol, "modulate:a", 0.72, 0.55)


var _sound_cue: Label = null
var _sound_cue_tween: Tween = null


func show_sound_cue(words: String) -> void:
	if words == "":
		return
	if _sound_cue == null or not is_instance_valid(_sound_cue):
		_sound_cue = Label.new()
		_sound_cue.name = "SoundCue"
		_sound_cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sound_cue.z_index = PanelTheme.Z_STACK
		PanelTheme.as_serif_italic(_sound_cue, PanelTheme.SIZE_BODY)
		PanelTheme.paint_fg(_sound_cue, "title")
		add_child(_sound_cue)
	_sound_cue.text = words
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_sound_cue.position = Vector2(vp.x * 0.5 - 80.0, vp.y * 0.62)
	_sound_cue.modulate.a = 0.0
	_sound_cue.visible = true
	if _sound_cue_tween != null and _sound_cue_tween.is_valid():
		_sound_cue_tween.kill()
	var hold: float = 0.15 if AccessibilityRuntime.reduced_motion_enabled() else 0.9
	_sound_cue_tween = create_tween()
	_sound_cue_tween.tween_property(_sound_cue, "modulate:a", 1.0, 0.12)
	_sound_cue_tween.tween_interval(hold)
	_sound_cue_tween.tween_property(_sound_cue, "modulate:a", 0.0, 0.25)


func _show_follow_thought_typewriter(speaker: Fish, speaker_name: String, text: String,
		is_reply: bool = false) -> void:
	if _chat_active() or _follow_target != speaker or not is_instance_valid(speaker):
		return
	var line: String = text.strip_edges()
	if line == "":
		_clear_follow_thought_ui()
		return
	_dismiss_chat_actions()
	_ensure_follow_thought_symbol(speaker)
	_pulse_follow_thought_symbol()
	if _follow_thought_strip == null:
		_build_follow_thought_ui()
	_layout_follow_thought_strip()
	_follow_thought_strip_name.text = speaker_name if not is_reply else "— %s" % speaker_name
	if _follow_name_rule != null and speaker != null:
		var ink: Color = speaker.base_color
		ink.a = 0.9
		_follow_name_rule.color = ink
	_follow_thought_tw_full = line
	_follow_thought_tw_idx = 0
	_follow_thought_tw_gen += 1
	var gen: int = _follow_thought_tw_gen
	_follow_thought_strip_body.text = ""
	_follow_thought_strip_body.visible = true
	_follow_thought_strip.visible = true
	_follow_thought_strip.modulate.a = 0.0
	_refresh_keeper_history()
	_follow_inner_thought_last_line = line
	_follow_inner_thought_cd = FOLLOW_INNER_THOUGHT_INTERVAL_S
	var fade := create_tween()
	fade.tween_property(_follow_thought_strip, "modulate:a", 1.0, 0.22)
	_follow_thought_typewriter_step(gen)


func _follow_thought_typewriter_step(gen: int) -> void:
	if gen != _follow_thought_tw_gen:
		return
	if _follow_thought_strip_body == null:
		return
	if _follow_thought_tw_idx >= _follow_thought_tw_full.length():
		_layout_follow_thought_strip()
		return
	_follow_thought_tw_idx += 1
	_chat_scroll.visible = true
	_follow_thought_strip_body.text = _follow_thought_tw_full.substr(0, _follow_thought_tw_idx)
	if _follow_thought_tw_idx >= _follow_thought_tw_full.length():
		_layout_follow_thought_strip()
	var delay: float = FOLLOW_THOUGHT_CHAR_S
	var ch: String = _follow_thought_tw_full.substr(_follow_thought_tw_idx - 1, 1)
	if ch in [".", ",", "!", "?", ";", ":"]:
		delay *= 2.6
	elif ch == " ":
		delay *= 0.55
	var tree := get_tree()
	if tree == null:
		return
	tree.create_timer(delay).timeout.connect(
			func() -> void: _follow_thought_typewriter_step(gen), CONNECT_ONE_SHOT)


func _tick_follow_inner_thoughts(dt: float) -> void:
	if _chat_active():
		return
	if _follow_mode == FollowMode.OFF or _sim == null:
		return
	if _follow_target == null or not is_instance_valid(_follow_target) or not (_follow_target is Fish):
		return
	var cfg := _cfg()
	if cfg == null or not bool(cfg.effective_fish_thought_voice_enabled()):
		return
	if _follow_thought_tw_full != "" and _follow_thought_tw_idx < _follow_thought_tw_full.length():
		return
	_follow_inner_thought_cd -= dt
	if _follow_inner_thought_cd > 0.0:
		return
	_follow_inner_thought_cd = FOLLOW_INNER_THOUGHT_INTERVAL_S
	var f: Fish = _follow_target as Fish
	var bucket: int = int(Time.get_unix_time_from_system() / int(FOLLOW_INNER_THOUGHT_INTERVAL_S))
	var thought: String = String(_sim.request_creature_thought(f, "follow_%d" % bucket)).strip_edges()
	if thought == "" or thought == _follow_inner_thought_last_line:
		return
	_show_follow_thought_typewriter(f, _creature_display_name(f), thought)


func _ensure_workspace_inspector() -> void:
	if _workspace_inspector != null and is_instance_valid(_workspace_inspector):
		return
	_workspace_inspector = Label.new()
	_workspace_inspector.visible = false
	_workspace_inspector.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_workspace_inspector.custom_minimum_size = Vector2(360, 200)
	_workspace_inspector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.apply_font(_workspace_inspector, PanelTheme.FONT_MONO, PanelTheme.SIZE_CAPTION)
	_workspace_inspector.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88, 0.92))
	add_child(_workspace_inspector)


func _tick_workspace_inspector(dt: float) -> void:
	var cfg: Node = _cfg()
	var show_panel: bool = OS.is_debug_build()
	if cfg != null and cfg.get("inner_life_panel") != null:
		show_panel = bool(cfg.inner_life_panel)
	if not show_panel or _chat_active():
		if _workspace_inspector != null and is_instance_valid(_workspace_inspector):
			_workspace_inspector.visible = false
		return
	_ensure_workspace_inspector()
	if _follow_target == null or not is_instance_valid(_follow_target) or not (_follow_target is Fish):
		_workspace_inspector.visible = false
		return
	_workspace_inspector_accum += dt
	if _workspace_inspector_accum < 0.25:
		return
	_workspace_inspector_accum = 0.0
	var f: Fish = _follow_target as Fish
	MindDebug.set_inspector_fish(f)
	var lines: PackedStringArray = PackedStringArray()
	lines.append(MindDebug.inspector_text(f))
	if f.get("_spark_signals") is Dictionary:
		var sig: Dictionary = f._spark_signals as Dictionary
		lines.append("affect v=%.2f a=%.2f · φ=%.2f" % [
			float(sig.get("valence", 0.0)), float(sig.get("arousal", 0.0)),
			float(sig.get("phi_proxy", 0.0))])
	var stream: PackedStringArray = MindDebug.stream_log()
	if stream.size() > 0:
		lines.append("--- stream ---")
		for i in range(maxi(0, stream.size() - 4), stream.size()):
			lines.append(stream[i])
	_workspace_inspector.text = "\n".join(lines)
	if _ui_panels != null and _ui_panels.is_region_open(HudLayout.LEFT_COLUMN):
		_workspace_inspector.visible = false
		return
	_workspace_inspector.visible = true
	_place_workspace_inspector(_ui_regions())


func _ensure_perf_hud() -> void:
	if _perf_hud != null and is_instance_valid(_perf_hud):
		return
	_perf_hud = Label.new()
	_perf_hud.visible = false
	_perf_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.apply_font(_perf_hud, PanelTheme.FONT_MONO, PanelTheme.SIZE_CAPTION)
	_perf_hud.add_theme_color_override("font_color", Color(0.75, 0.88, 0.78, 0.85))
	add_child(_perf_hud)


func _sample_palette_color_count() -> int:
	if display == null or display.texture == null:
		return -1
	var img: Image = display.texture.get_image()
	if img == null or img.get_width() < 8:
		return -1
	# Deliberate integer division: these are pixel strides for the sampling
	# loop below, so the truncation is the point.
	@warning_ignore("integer_division")
	var step_x: int = maxi(1, img.get_width() / 96)
	@warning_ignore("integer_division")
	var step_y: int = maxi(1, img.get_height() / 54)
	var seen: Dictionary = {}
	for y in range(0, img.get_height(), step_y):
		for x in range(0, img.get_width(), step_x):
			var c: Color = img.get_pixel(x, y)
			var key: int = (int(c.r * 255.0) << 16) | (int(c.g * 255.0) << 8) | int(c.b * 255.0)
			seen[key] = true
	return seen.size()


func _tick_perf_hud(dt: float) -> void:
	var cfg: Node = _cfg()
	if cfg == null or not bool(cfg.get("perf_hud_enabled") if cfg.get("perf_hud_enabled") != null else false):
		if _perf_hud != null and is_instance_valid(_perf_hud):
			_perf_hud.visible = false
		return
	_ensure_perf_hud()
	var fish_n: int = _sim.fish.size() if _sim != null else 0
	var draw_n: int = floori(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_palette_count_accum += dt
	if _palette_count_accum >= 1.25 or _palette_count_cached < 0:
		_palette_count_accum = 0.0
		_palette_count_cached = _sample_palette_color_count()
	var pal_line: String = ""
	if _palette_count_cached >= 0:
		var ok: String = "ok" if _palette_count_cached <= 48 else "OVER"
		pal_line = " · colours %d/48 %s" % [_palette_count_cached, ok]
	_perf_hud.text = PerfGovernor.hud_line(fish_n, draw_n) + pal_line
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_perf_hud.position = Vector2(vp.x - 520.0, 8.0)
	_perf_hud.visible = true



func _on_guardian_llm_status(message: String) -> void:
	if message.strip_edges() == "":
		return
	var low: String = message.to_lower()
	# Download progress / errors / template demotion / timeout / queue drop.
	# Dedup window in _push_notification keeps chatter bursts from toast-spamming.
	var toast: bool = low.contains("download") or low.contains("error") \
			or low.contains("template") or low.contains("timeout") \
			or low.contains("queue") or low.contains("waiting for your choice")
	if not toast:
		return
	var sev: String = NOTIF_SEVERITY_IMPORTANT if (low.contains("error") \
			or low.contains("timeout") or low.contains("queue")) \
			else NOTIF_SEVERITY_INFO
	_push_notification("guardian_llm", sev, "Guardian mind", message, true)


func _on_guardian_consent_required(needs_download: bool) -> void:
	# COMMS #281 — no LLM consent modal in the first five minutes.
	var now_s: float = Time.get_ticks_msec() / 1000.0
	if CommsInbox.consent_deferred(_comms_session_start_s, now_s):
		_comms_pending_consent = needs_download
		_arm_consent_defer_timer()
		return
	_show_guardian_consent_modal(needs_download)


func _arm_consent_defer_timer() -> void:
	if _comms_consent_timer_armed:
		return
	_comms_consent_timer_armed = true
	var remaining: float = CommsInbox.CONSENT_DEFER_S \
			- ((Time.get_ticks_msec() / 1000.0) - _comms_session_start_s)
	if remaining < 0.05:
		remaining = 0.05
	get_tree().create_timer(remaining).timeout.connect(_flush_deferred_consent)


func _flush_deferred_consent() -> void:
	_comms_consent_timer_armed = false
	if _comms_pending_consent == null:
		return
	var needs: bool = bool(_comms_pending_consent)
	_comms_pending_consent = null
	_show_guardian_consent_modal(needs)


func _show_guardian_consent_modal(needs_download: bool) -> void:
	var cfg := AppServices.tank_config()
	if not needs_download and cfg != null and bool(cfg.guardian_mind_info_seen):
		return
	# First-run north star already explains private voice — don't follow with
	# a near-identical BUNDLED_INFO modal (double consent).
	if not needs_download and _voice_ui_enabled() \
			and not bool(OnboardingLegibility.global_pref("sentience_north_star_seen", false)):
		_guardian_bundled_via_north_star = true
		return
	queue_intro_dialog("guardian_consent", func() -> Control:
		_show_guardian_consent_now(needs_download)
		return _guardian_consent_layer)


func _show_guardian_consent_now(needs_download: bool) -> void:
	if _guardian_consent_layer != null and is_instance_valid(_guardian_consent_layer):
		return
	var glm := AppServices.guardian_llm()
	if glm == null:
		# Returning without a Control leaves the intro factory null → queue
		# re-queues without burning `guardian_consent`. Never call
		# on_consent_result / on_bundled_info_dismissed without a real UI choice.
		return
	var modal_root := PanelTheme.make_modal_root(self, PanelTheme.Z_GUARDIAN)
	var backdrop: Control = modal_root["overlay"]
	_guardian_consent_layer = backdrop
	var mode: int = GuardianMindOnboarding.Mode.DOWNLOAD if needs_download \
			else GuardianMindOnboarding.Mode.BUNDLED_INFO
	var modal: PanelContainer = GuardianMindOnboarding.open_in(backdrop, mode)
	modal.closed.connect(func(accepted: bool) -> void:
		if is_instance_valid(backdrop):
			backdrop.queue_free()
		_guardian_consent_layer = null
		# Resolve through the same glm captured at open — never dismiss without
		# delivering a consent result to the autoload.
		if needs_download:
			glm.on_consent_result(accepted)
		else:
			glm.on_bundled_info_dismissed(accepted))


# Human-readable "what is this creature doing right now", from its state machine.
func creature_activity_label(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node is Fish:
		var fa := ["Cruising", "Foraging", "Courting", "Spawning", "Fleeing", "Resting"]
		var m: int = int(node.current_mode)
		return fa[m] if m >= 0 and m < fa.size() else ""
	if node is Shrimp:
		var sa := ["Wandering", "Scavenging", "Climbing", "Nibbling", "Hunting", "Courting", "Resting", "Cleaning"]
		var m2: int = int(node.current_mode)
		return sa[m2] if m2 >= 0 and m2 < sa.size() else ""
	var scr: Script = node.get_script()
	var p: String = scr.resource_path if scr != null else ""
	if p.ends_with("clam.gd") and node.get("current_mode") != null:
		var ca := ["Resting", "Opening", "Filtering", "Closing"]
		var m3: int = int(node.current_mode)
		return ca[m3] if m3 >= 0 and m3 < ca.size() else ""
	if p.ends_with("snail.gd"):
		return "Grazing"  # snails have no state machine; they graze
	return ""


# A relationship blurb: a paired partner takes priority, else the strongest
# grudge (a rival), resolved to a living creature's name. "" if neither.
func _creature_relationship_line(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	var partner_v: Variant = node.get("partner")
	if partner_v != null and is_instance_valid(partner_v):
		var pn: String = _creature_display_name(partner_v)
		if pn != "":
			return "♥ Paired with %s" % pn
	var grudges_v: Variant = node.get("grudges")
	if grudges_v is Dictionary and not (grudges_v as Dictionary).is_empty():
		var best_id := ""
		var best_t := 0.0
		for gid in (grudges_v as Dictionary):
			var tg: float = float((grudges_v as Dictionary)[gid])
			if tg > best_t:
				best_t = tg
				best_id = String(gid)
		var rival: Node = _find_creature_by_id(best_id)
		if rival != null:
			var rn: String = _creature_display_name(rival)
			if rn != "":
				return "⚔ Wary of %s" % rn
	return ""


func _find_creature_by_id(cid: String) -> Node:
	if _sim == null or not _sim.has_method("living_creatures") or cid == "":
		return null
	for c in _sim.living_creatures():
		if c.get("id") != null and String(c.id) == cid:
			return c
	return null


# A pulsing cyan ring on the followed creature so it's findable in the tank even
# outside the portal. Lives under `world`; repositioned + pulsed each frame.
# Subtle depth-of-field that focuses on the creature you're following, blurring
# the far layers so the eye locks onto the subject — a cinematic, intimate read.
# Disabled (and the blur eased off) when not following.
var _follow_cam_attr: CameraAttributesPractical = null
var _follow_dof_amount: float = 0.0
# VISUAL_TRUTH_500 #408 — eased DOF distance/softness (not snapped).
const FOLLOW_DOF_EASE_S: float = 0.4
var _follow_dof_far_dist: float = 7.2
var _follow_dof_far_trans: float = 2.0
var _follow_dof_near_dist: float = 0.2
var _follow_dof_near_trans: float = 1.6


func _update_follow_dof(dt: float) -> void:
	if camera == null:
		return
	# DOF is cinematic-only: a plain click-select (PIP) must leave the main
	# camera's look alone, including focus blur. Room/photo DOF stay separate.
	var want_follow: bool = _follow_mode == FollowMode.CINEMATIC and _follow_target != null \
		and is_instance_valid(_follow_target)
	var cfg_dof := _cfg()
	var want_room: bool = cfg_dof != null and bool(cfg_dof.get("tank_room_dof"))
	# REAL_TANK_FIDELITY #189–190 — photo / macro shallow DOF.
	var want_photo: bool = cfg_dof != null and (
		bool(cfg_dof.get("photo_handheld")) or bool(cfg_dof.get("photo_macro_mode")))
	if cfg_dof != null and not bool(cfg_dof.follow_depth_of_field):
		want_follow = false
	var want: bool = want_follow or want_room or want_photo
	# Ease the effect in/out so toggling follow doesn't pop the focus.
	_follow_dof_amount = lerpf(_follow_dof_amount, 1.0 if want else 0.0, 0.12)
	if _follow_dof_amount < 0.01 and not want:
		if _follow_cam_attr != null:
			_follow_cam_attr.dof_blur_far_enabled = false
			_follow_cam_attr.dof_blur_near_enabled = false
		return
	if _follow_cam_attr == null:
		_follow_cam_attr = CameraAttributesPractical.new()
	if camera.attributes != _follow_cam_attr:
		camera.attributes = _follow_cam_attr
	var dist: float = 6.0
	if want_follow:
		dist = maxf(camera.global_position.distance_to(_follow_target.global_position), 0.5)
		if _cinema_active:
			var rack: float = _CinemaTour.rack_focus(_cinema_shot_t,
				_CinemaTour.shot_seconds(_cinema_shot, _cinema_is_night()))
			dist = lerpf(maxf(dist * 0.42, 0.8), dist, rack)
	elif want_room or want_photo:
		dist = maxf(camera.global_position.distance_to(target), 0.5)
		if _photo_focus_dist > 0.2:
			dist = _photo_focus_dist
	var blur_strength: float = 0.06
	var far_soft: float = 2.0
	var near_soft: float = 1.6
	var focus_margin: float = 1.2
	var near_on: bool = true
	if cfg_dof != null:
		if want_photo:
			blur_strength = _PhotoLens.aperture_blur(_photo_fstop)
			if String(cfg_dof.get("render_look")) == "pixel":
				blur_strength = 0.0
			far_soft = 1.4 if bool(cfg_dof.get("photo_macro_mode")) else 2.2
			near_soft = 1.1
			focus_margin = 0.55 if bool(cfg_dof.get("photo_macro_mode")) else 1.0
			near_on = true
		elif want_follow:
			blur_strength = float(cfg_dof.follow_dof_blur_strength)
			far_soft = float(cfg_dof.follow_dof_far_softness)
			near_soft = float(cfg_dof.follow_dof_near_softness)
			focus_margin = float(cfg_dof.follow_dof_focus_margin)
			near_on = bool(cfg_dof.follow_dof_near_enabled)
		elif want_room:
			blur_strength = float(cfg_dof.tank_room_dof_blur)
			far_soft = 3.2
			near_soft = 2.4
			focus_margin = 2.0
			near_on = false
	var goal_far: float = dist + focus_margin
	var goal_near: float = maxf(dist - focus_margin * 1.15, 0.2)
	var dof_step: float = clampf(dt / FOLLOW_DOF_EASE_S, 0.0, 1.0)
	_follow_dof_far_dist = lerpf(_follow_dof_far_dist, goal_far, dof_step)
	_follow_dof_far_trans = lerpf(_follow_dof_far_trans, far_soft, dof_step)
	_follow_dof_near_dist = lerpf(_follow_dof_near_dist, goal_near, dof_step)
	_follow_dof_near_trans = lerpf(_follow_dof_near_trans, near_soft, dof_step)
	_follow_cam_attr.dof_blur_far_enabled = true
	_follow_cam_attr.dof_blur_far_distance = _follow_dof_far_dist
	_follow_cam_attr.dof_blur_far_transition = _follow_dof_far_trans
	_follow_cam_attr.dof_blur_near_enabled = near_on
	_follow_cam_attr.dof_blur_near_distance = _follow_dof_near_dist
	_follow_cam_attr.dof_blur_near_transition = _follow_dof_near_trans
	_follow_cam_attr.dof_blur_amount = blur_strength * _follow_dof_amount

	# Per-fish audio presence: pan the aquatic ambience toward where the
	# followed creature sits on screen, so the Portal cam feels intimate.
	var audio := get_node_or_null("AmbientAudio")
	if audio != null and audio.has_method("set_presence_pan"):
		if want_follow and _follow_target != null \
				and not camera.is_position_behind(_follow_target.global_position):
			var sp: Vector2 = camera.unproject_position(_follow_target.global_position)
			var vw: float = maxf(float(sub_viewport.size.x), 1.0)
			audio.set_presence_pan(clampf((sp.x / vw) * 2.0 - 1.0, -1.0, 1.0) * _follow_dof_amount)
		else:
			audio.set_presence_pan(0.0)


func _update_follow_reticle(dt: float) -> void:
	var on: bool = _follow_mode != FollowMode.OFF and _follow_target != null \
		and is_instance_valid(_follow_target)
	if not on:
		if _follow_reticle != null and is_instance_valid(_follow_reticle):
			_follow_reticle.visible = false
		return
	if _follow_reticle == null or not is_instance_valid(_follow_reticle):
		if world == null or not is_instance_valid(world):
			return
		_follow_reticle = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.46
		torus.outer_radius = 0.56
		_follow_reticle.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.35, 0.9, 1.0, 0.55)
		mat.emission_enabled = true
		mat.emission = Color(0.35, 0.9, 1.0)
		mat.emission_energy_multiplier = 1.4
		_follow_reticle.material_override = mat
		_follow_reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(_follow_reticle)
	_follow_reticle_age += dt
	var bracket: float = CameraController.reticle_alpha(_follow_reticle_age)
	_follow_reticle.visible = bracket > 0.02
	_follow_reticle.global_position = _follow_target.global_position
	_reticle_phase += dt
	var pulse: float = 1.0 + 0.06 * sin(_reticle_phase * 3.0)
	_follow_reticle.scale = Vector3(pulse, pulse, pulse) * 0.72
	if _follow_reticle.material_override is StandardMaterial3D:
		var rmat: StandardMaterial3D = _follow_reticle.material_override as StandardMaterial3D
		rmat.albedo_color.a = bracket


# SENTIENCE_THE_SPARK #70 — subtle halo on what the followed fish attends to.
func _update_attention_halo(dt: float) -> void:
	var show: bool = _follow_mode != FollowMode.OFF and _follow_target != null \
		and is_instance_valid(_follow_target) and _follow_target is Fish
	if not show:
		if _attention_halo != null and is_instance_valid(_attention_halo):
			_attention_halo.visible = false
		return
	var ff: Fish = _follow_target as Fish
	var focus: String = str(ff.attention_focus if ff.get("attention_focus") != null else "")
	var focus_pos: Vector3 = ff._interest_target if ff.get("_interest_target") is Vector3 else Vector3.ZERO
	if focus == "" or focus_pos.length_squared() < 0.04 \
			or focus_pos.distance_squared_to(ff.global_position) < 0.16:
		if _attention_halo != null and is_instance_valid(_attention_halo):
			_attention_halo.visible = false
		return
	if _attention_halo == null or not is_instance_valid(_attention_halo):
		if world == null or not is_instance_valid(world):
			return
		_attention_halo = MeshInstance3D.new()
		var disc := TorusMesh.new()
		disc.inner_radius = 0.22
		disc.outer_radius = 0.30
		_attention_halo.mesh = disc
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.82, 0.35, 0.42)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.78, 0.28)
		mat.emission_energy_multiplier = 1.1
		_attention_halo.material_override = mat
		_attention_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(_attention_halo)
	_attention_halo.visible = true
	_attention_halo.global_position = focus_pos
	_reticle_phase += dt
	var halo_pulse: float = 1.0 + 0.14 * sin(_reticle_phase * 4.2)
	_attention_halo.scale = Vector3(halo_pulse, halo_pulse, halo_pulse)


# Re-acquire and re-follow the saved creature after a tank load. Called by
# SaveManager.try_load once creatures are spawned (see save_manager.gd).
func restore_follow_from_save(d: Dictionary) -> void:
	var sim_d: Dictionary = d.get("sim", {})
	var fid: String = String(sim_d.get("followed_id", ""))
	if fid == "" or _sim == null or not _sim.has_method("living_creatures"):
		return
	set_cycle_scope(int(sim_d.get("cycle_scope", CycleScope.ALL)))
	var c: Node = _find_creature_by_id(fid)
	if c != null:
		follow_creature(c, int(sim_d.get("follow_mode", FollowMode.PIP)))


# Open the Library modal focused on the followed creature's species.
func view_followed_in_library() -> void:
	_open_followed_in_library(false)


# Open the Library on the followed creature's species, in lineage (tree) view.
func view_followed_lineage() -> void:
	_open_followed_in_library(true)


func _open_followed_in_library(tree: bool) -> void:
	if _follow_target == null or not is_instance_valid(_follow_target) \
			or not _follow_target.has_method("get_saved_genome"):
		return
	var lib := AppServices.species_library()
	if lib == null or library_panel == null:
		return
	var key: String = ""
	if lib.has_method("species_key"):
		key = String(lib.species_key(_follow_target.get_saved_genome()))
	if _ui_panels != null:
		_ui_panels.open_modal(UiPanelManager.MODAL_LIBRARY)
	if library_panel.has_method("select_species"):
		library_panel.select_species(key, tree)


# Quick-jump the camera to the player's primary favorite (cinematic).
func follow_primary_favorite() -> void:
	if _sim == null or not _sim.has_method("primary_favorite_creature"):
		return
	var c: Node = _sim.primary_favorite_creature()
	if c != null and is_instance_valid(c):
		follow_creature(c, FollowMode.CINEMATIC)
		_haptic(10)


# Follow a random creature within the current cycle scope (the Residents shuffle).
func follow_random() -> void:
	var pool: Array = _cycle_pool()
	if pool.is_empty() and _sim != null and _sim.has_method("living_creatures"):
		pool = _sim.living_creatures()
	if pool.is_empty():
		return
	var pick: Node = pool[randi() % pool.size()]
	if pick == _follow_target and pool.size() > 1:
		pick = pool[(pool.find(_follow_target) + 1) % pool.size()]
	follow_creature(pick, _follow_mode if _follow_mode != FollowMode.OFF else FollowMode.PIP)
	_haptic(8)


# Copy the followed creature's genome as a shareable strain code to the clipboard.
func share_followed_strain() -> void:
	if _follow_target == null or not is_instance_valid(_follow_target) \
			or not _follow_target.has_method("get_saved_genome"):
		return
	var lib := AppServices.species_library()
	if lib == null or not lib.has_method("encode_strain"):
		return
	var code: String = lib.encode_strain(_follow_target.get_saved_genome())
	if code == "":
		return
	DisplayServer.clipboard_set(code)
	if has_method("push_notification"):
		_push_notification("residents", "info", "Strain copied",
			"%s's strain code is on your clipboard" % _creature_display_name(_follow_target), true)


func toggle_follow_lock() -> void:
	_follow_lock = not _follow_lock

func is_follow_lock() -> bool:
	return _follow_lock

func is_cinema_active() -> bool:
	return _cinema_active


const CINEMA_CURSOR_IDLE_S: float = 3.0


func _sync_cinema_cursor() -> void:
	var hide_cursor: bool = _cinema_active and _hud_idle_seconds > CINEMA_CURSOR_IDLE_S
	var mode: Input.MouseMode = Input.MOUSE_MODE_HIDDEN if hide_cursor else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode

func toggle_cinema_mode() -> void:
	set_cinema_mode(not _cinema_active)

# Auto-tour: cinematic-follow the first creature in scope, then advance every
# CINEMA_INTERVAL_S of no interaction (see _process + _notify_hud_input).
func set_cinema_mode(on: bool, auto: bool = false) -> void:
	_cinema_active = on
	_cinema_accum = 0.0
	_cinema_auto = on and auto
	_cinema_shot = 0
	_cinema_shot_t = 0.0
	_cinema_letter_t = 0.0 if on else 0.0
	if on:
		_apply_cinema_shot()
		_set_photo_letterbox(true)
	else:
		_set_photo_letterbox(false)
		_set_cinema_hud_alpha(1.0)
		_sync_cinema_cursor()


func cinema_cut_to_event(kind: String, creature: Node) -> void:
	if not _cinema_active:
		return
	var shot: int = _CinemaTour.shot_for_event(kind)
	if shot < 0 or creature == null or not is_instance_valid(creature):
		return
	_cinema_shot = shot
	_cinema_shot_t = 0.0
	follow_creature(creature, FollowMode.CINEMATIC)


func _cinema_is_night() -> bool:
	if _sim == null or _sim.get("day_phase") == null:
		return false
	var phase: float = fposmod(float(_sim.day_phase), 1.0)
	return phase < 0.18 or phase > 0.78


func _tick_cinema_tour(dt: float) -> void:
	_cinema_shot_t += dt
	_cinema_letter_t += dt
	var alpha: float = _CinemaTour.letterbox_alpha(_cinema_letter_t, 1.0)
	_set_cinema_letterbox_alpha(alpha)
	_set_cinema_hud_alpha(1.0 - alpha)
	var length: float = _CinemaTour.shot_seconds(_cinema_shot, _cinema_is_night())
	if _cinema_shot_t >= length:
		_cinema_shot += 1
		_cinema_shot_t = 0.0
		_apply_cinema_shot()


func _apply_cinema_shot() -> void:
	var shot_id: String = _CinemaTour.shot_name(_cinema_shot)
	var night: bool = _cinema_is_night()
	if shot_id == "follow":
		var pool: Array = _cycle_pool()
		if pool.is_empty() and _sim != null and _sim.has_method("living_creatures"):
			pool = _sim.living_creatures()
		if not pool.is_empty():
			follow_creature(pool[0], FollowMode.CINEMATIC)
		return
	if _follow_mode != FollowMode.OFF:
		var keep: bool = _cinema_active
		clear_follow()
		_cinema_active = keep
	var hero: Dictionary = _default_camera_for_tank()
	var goal_r: float = float(hero["radius"])
	if shot_id == "push":
		goal_r *= 0.62 if night else 0.74
	elif shot_id == "wide":
		goal_r *= 1.35
	hero["radius"] = goal_r
	_glide_camera_to(hero, 1.0)


func _set_cinema_letterbox_alpha(alpha: float) -> void:
	for bar in [
		_photo_letterbox_top, _photo_letterbox_bottom,
		_photo_letterbox_left, _photo_letterbox_right,
	]:
		if bar != null and is_instance_valid(bar):
			bar.modulate.a = alpha


func _set_cinema_hud_alpha(alpha: float) -> void:
	var tint := Color(1, 1, 1, alpha)
	for node in [top_hud, right_rail, footer_bar]:
		if node != null and is_instance_valid(node):
			node.modulate = tint


# ---- Multi-tank showreel (shelf button + WALSTAD_SHOWREEL) ----

func _begin_showreel_presentation() -> void:
	if not ShowreelTour.is_active() or _showreel_advancing:
		return
	ShowreelTour.resume_into_active_slot(_cfg())
	_showreel_presenting = true
	_showreel_dwell_t = 0.0
	_showreel_chrome_t = 0.0
	_ensure_showreel_overlay()
	_refresh_showreel_copy()
	# Clean store framing: immersive chrome + cinema shot cycle.
	if not _immersive_mode:
		_immersive_mode = true
		_apply_immersive_mode_immediate()
	if _immersive_exit_btn != null:
		_immersive_exit_btn.visible = false
	set_cinema_mode(true, false)
	_auto_orbit = true
	_showreel_pulse_chrome()


func _ensure_showreel_overlay() -> void:
	if _showreel_layer != null and is_instance_valid(_showreel_layer):
		return
	var layer := Control.new()
	layer.name = "ShowreelOverlay"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = PanelTheme.Z_TUTORIAL + 6
	add_child(layer)
	_showreel_layer = layer

	var brand := Label.new()
	brand.text = "walstad loom"
	brand.set_anchors_preset(Control.PRESET_TOP_WIDE)
	brand.offset_top = 28.0
	brand.offset_bottom = 56.0
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_serif_italic(brand, PanelTheme.SIZE_CAPTION)
	brand.add_theme_color_override("font_color", Color(0.92, 0.9, 0.84, 0.72))
	layer.add_child(brand)

	var title := Label.new()
	title.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	title.offset_top = -118.0
	title.offset_bottom = -78.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_serif(title, PanelTheme.SIZE_TITLE, true)
	title.add_theme_color_override("font_color", Color(0.97, 0.95, 0.9))
	layer.add_child(title)
	_showreel_title = title

	var tag := Label.new()
	tag.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tag.offset_top = -76.0
	tag.offset_bottom = -52.0
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_sans(tag, PanelTheme.SIZE_BODY)
	tag.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78, 0.92))
	layer.add_child(tag)
	_showreel_tagline = tag

	var prog := Label.new()
	prog.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	prog.offset_top = -48.0
	prog.offset_bottom = -28.0
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_sans(prog, PanelTheme.SIZE_CAPTION)
	prog.add_theme_color_override("font_color", Color(0.78, 0.76, 0.7, 0.7))
	layer.add_child(prog)
	_showreel_progress = prog

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	row.anchor_left = 1.0
	row.offset_left = -280.0
	row.offset_right = -20.0
	row.offset_top = 18.0
	row.offset_bottom = 56.0
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	layer.add_child(row)

	var pause_btn := PanelTheme.make_ghost_button(tr("Pause"))
	pause_btn.focus_mode = Control.FOCUS_ALL
	pause_btn.pressed.connect(_toggle_showreel_pause)
	row.add_child(pause_btn)

	var next_btn := PanelTheme.make_ghost_button(tr("Next →"))
	next_btn.focus_mode = Control.FOCUS_ALL
	next_btn.pressed.connect(func(): _advance_showreel(1))
	row.add_child(next_btn)

	var exit_btn := PanelTheme.make_secondary_button(tr("Exit showreel"))
	exit_btn.focus_mode = Control.FOCUS_ALL
	exit_btn.pressed.connect(_exit_showreel)
	row.add_child(exit_btn)

	var hint := Label.new()
	hint.text = tr("Esc exit · ← → change tank · Space pause")
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -26.0
	hint.offset_bottom = -8.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.as_sans(hint, PanelTheme.SIZE_CAPTION)
	hint.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62, 0.55))
	layer.add_child(hint)
	_showreel_hint = hint


func _refresh_showreel_copy() -> void:
	if _showreel_title != null:
		_showreel_title.text = ShowreelTour.title_for_current()
	if _showreel_tagline != null:
		_showreel_tagline.text = ShowreelTour.tagline_for_current()
	if _showreel_progress != null:
		_showreel_progress.text = tr("Showreel  %s") % ShowreelTour.progress_label()


func _showreel_pulse_chrome() -> void:
	_showreel_chrome_t = 0.0
	if _showreel_layer == null:
		return
	_showreel_layer.modulate.a = 1.0


func _tick_showreel(dt: float) -> void:
	if not _showreel_presenting or _showreel_advancing:
		return
	if not ShowreelTour.is_active():
		_showreel_presenting = false
		return
	_showreel_chrome_t += dt
	if _showreel_layer != null and is_instance_valid(_showreel_layer):
		# Titles linger, then ease out so the tank owns the frame for recording.
		var a: float = 1.0
		if _showreel_chrome_t > 5.5:
			a = clampf(1.0 - (_showreel_chrome_t - 5.5) / 1.4, 0.08, 1.0)
		_showreel_layer.modulate.a = a
	if ShowreelTour.is_paused():
		return
	_showreel_dwell_t += dt
	var need: float = ShowreelTour.dwell_seconds() + ShowreelTour.SETTLE_PAD_S
	if _showreel_dwell_t >= need:
		_advance_showreel(1)


func _toggle_showreel_pause() -> void:
	if not _showreel_presenting:
		return
	ShowreelTour.set_paused(not ShowreelTour.is_paused())
	_showreel_pulse_chrome()
	if _showreel_progress != null:
		var base: String = tr("Showreel  %s") % ShowreelTour.progress_label()
		_showreel_progress.text = ("%s  ·  %s" % [base, tr("paused")]) \
				if ShowreelTour.is_paused() else base


func _handle_showreel_shortcuts() -> void:
	if not _showreel_presenting or _showreel_advancing:
		return
	_handle_shortcut(KEY_SPACE, _toggle_showreel_pause)
	_handle_shortcut(KEY_RIGHT, func(): _advance_showreel(1))
	_handle_shortcut(KEY_N, func(): _advance_showreel(1))
	_handle_shortcut(KEY_LEFT, func(): _advance_showreel(-1))
	_handle_shortcut(KEY_PERIOD, func(): _advance_showreel(1))
	_handle_shortcut(KEY_COMMA, func(): _advance_showreel(-1))
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_showreel_pulse_chrome()


func _advance_showreel(delta: int = 1) -> void:
	if _showreel_advancing or not ShowreelTour.is_active():
		return
	_showreel_advancing = true
	_showreel_presenting = false
	set_cinema_mode(false)
	var wipe := ColorRect.new()
	wipe.color = Color(0, 0, 0, 0)
	wipe.set_anchors_preset(Control.PRESET_FULL_RECT)
	wipe.mouse_filter = Control.MOUSE_FILTER_STOP
	wipe.z_index = PanelTheme.Z_TUTORIAL + 20
	add_child(wipe)
	_showreel_fade = wipe
	var tw := create_tween()
	var fade_s: float = 0.2 if AccessibilityRuntime.reduced_motion_enabled() else 0.85
	tw.tween_property(wipe, "color:a", 1.0, fade_s) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if not ShowreelTour.advance(_cfg(), null, delta):
			ShowreelTour.stop(_cfg())
			get_tree().change_scene_to_file("res://tank_menu.tscn")
			return
		get_tree().change_scene_to_file("res://main.tscn"))


func _exit_showreel() -> void:
	if _showreel_advancing:
		return
	_showreel_advancing = true
	_showreel_presenting = false
	set_cinema_mode(false)
	ShowreelTour.stop(_cfg())
	var wipe := ColorRect.new()
	wipe.color = Color(0.08, 0.1, 0.12, 0.0)
	wipe.set_anchors_preset(Control.PRESET_FULL_RECT)
	wipe.mouse_filter = Control.MOUSE_FILTER_STOP
	wipe.z_index = PanelTheme.Z_TUTORIAL + 20
	add_child(wipe)
	var tw := create_tween()
	var fade_s: float = 0.15 if AccessibilityRuntime.reduced_motion_enabled() else 0.55
	tw.tween_property(wipe, "color:a", 1.0, fade_s)
	tw.tween_callback(func() -> void:
		get_tree().change_scene_to_file("res://tank_menu.tscn"))


func _start_showreel_from_tank() -> void:
	if _showreel_advancing:
		return
	if ShowreelTour.is_active():
		_begin_showreel_presentation()
		return
	# Preserve the tank the player is leaving before swapping to the tour slot.
	var cfg := _cfg()
	if _save_restored and cfg != null and not bool(cfg.get("capture_mode")):
		await _save_active_tank_with_thumbnail()
	if not ShowreelTour.start(cfg):
		_push_notification("showreel", "warn", tr("Showreel"),
			tr("Could not start the showcase tour."), false)
		return
	_showreel_advancing = true
	var wipe := ColorRect.new()
	wipe.color = Color(0, 0, 0, 0)
	wipe.set_anchors_preset(Control.PRESET_FULL_RECT)
	wipe.mouse_filter = Control.MOUSE_FILTER_STOP
	wipe.z_index = PanelTheme.Z_TUTORIAL + 20
	add_child(wipe)
	var tw := create_tween()
	tw.tween_property(wipe, "color:a", 1.0, 0.7)
	tw.tween_callback(func() -> void:
		get_tree().change_scene_to_file("res://main.tscn"))


func _window_mouse_to_viewport(mouse: Vector2) -> Vector2:
	# Prefer Display-local coords (Retina-safe). Fall back to global rect math.
	if display != null and sub_viewport != null and display.size.x > 1.0:
		var local: Vector2 = display.get_local_mouse_position()
		if local.x >= 0.0 and local.y >= 0.0 \
				and local.x <= display.size.x and local.y <= display.size.y:
			return Vector2(
				local.x / display.size.x * float(sub_viewport.size.x),
				local.y / display.size.y * float(sub_viewport.size.y),
			)
		var rect: Rect2 = display.get_global_rect()
		if rect.size.x > 1.0 and rect.size.y > 1.0:
			var glocal: Vector2 = mouse - rect.position
			return Vector2(
				clampf(glocal.x / rect.size.x, 0.0, 1.0) * float(sub_viewport.size.x),
				clampf(glocal.y / rect.size.y, 0.0, 1.0) * float(sub_viewport.size.y),
			)
	if sub_viewport == null:
		return mouse
	var win_size: Vector2 = get_window().size
	var sv_size: Vector2 = Vector2(sub_viewport.size)
	return mouse * (sv_size / win_size)


func _subviewport_to_root_ui(sv_pos: Vector2) -> Vector2:
	# Inverse of _window_mouse_to_viewport — maps SubViewport pixels to root UI space.
	if display != null and sub_viewport != null and display.size.x > 1.0:
		var local: Vector2 = Vector2(
			clampf(sv_pos.x / float(sub_viewport.size.x), 0.0, 1.0) * display.size.x,
			clampf(sv_pos.y / float(sub_viewport.size.y), 0.0, 1.0) * display.size.y,
		)
		return display.get_global_rect().position + local
	if sub_viewport == null:
		return sv_pos
	var win_size: Vector2 = get_window().size
	var sv_size: Vector2 = Vector2(sub_viewport.size)
	if sv_size.x <= 0.0 or sv_size.y <= 0.0:
		return sv_pos
	return sv_pos * (win_size / sv_size)


func _gather_creatures() -> Array:
	var creatures: Array = _gather_creatures_scratch
	var seen: Dictionary = _gather_seen_scratch
	creatures.clear()
	seen.clear()
	if _sim != null:
		for f in _sim.fish:
			if is_instance_valid(f):
				var fid: int = f.get_instance_id()
				if not seen.has(fid):
					seen[fid] = true
					creatures.append(f)
		for s in _sim.shrimp:
			if is_instance_valid(s):
				var sid: int = s.get_instance_id()
				if not seen.has(sid):
					seen[sid] = true
					creatures.append(s)
		if _sim.snails_root != null:
			for sn in _sim.snails_root.get_children():
				if is_instance_valid(sn):
					var snid: int = sn.get_instance_id()
					if not seen.has(snid):
						seen[snid] = true
						creatures.append(sn)
	# Fallback: scan the scene tree if SimDriver arrays are empty/stale.
	if creatures.is_empty() and world != null:
		var fauna: Node = world.get_node_or_null("Fauna")
		if fauna != null:
			for c in fauna.get_children():
				if is_instance_valid(c) and c is Node3D:
					var cid: int = c.get_instance_id()
					if not seen.has(cid):
						seen[cid] = true
						creatures.append(c)
		var snails: Node = world.get_node_or_null("Snails")
		if snails != null:
			for c in snails.get_children():
				if is_instance_valid(c) and c is Node3D:
					var cid2: int = c.get_instance_id()
					if not seen.has(cid2):
						seen[cid2] = true
						creatures.append(c)
	return creatures


func _pick_creature_at_viewport(sv_pos: Vector2, creatures: Array,
		radius_override: float = -1.0) -> Node3D:
	if camera == null:
		return null
	# Pick radius: portal mode is most permissive; touch input gets a
	# fatter target than mouse because fingers are imprecise; otherwise the
	# desktop default. This makes small fish actually tappable on a phone
	# without sacrificing precision when a mouse is in use.
	var radius_px: float
	if radius_override > 0.0:
		radius_px = radius_override
	elif _follow_mode == FollowMode.PIP:
		radius_px = PORTAL_PICK_RADIUS_PX
	elif _is_touch_active():
		radius_px = PICK_RADIUS_PX_TOUCH
	else:
		radius_px = PICK_RADIUS_PX
	var best: Node3D = null
	var best_score: float = radius_px
	var origin: Vector3 = camera.project_ray_origin(sv_pos)
	var dir: Vector3 = camera.project_ray_normal(sv_pos)
	for c in creatures:
		var n: Node3D = c as Node3D
		if n == null:
			continue
		if camera.is_position_behind(n.global_position):
			continue
		var screen_pt: Vector2 = camera.unproject_position(n.global_position)
		var screen_dist: float = screen_pt.distance_to(sv_pos)
		var to_n: Vector3 = n.global_position - origin
		var t: float = to_n.dot(dir)
		var ray_dist: float = 9999.0
		if t > 0.05:
			var closest: Vector3 = origin + dir * t
			ray_dist = closest.distance_to(n.global_position)
		var score: float = minf(screen_dist, ray_dist * 24.0)
		if score < best_score:
			best_score = score
			best = n
	return best


func _pick_creature_from_display(creatures: Array) -> Node3D:
	if display == null or sub_viewport == null:
		return null
	var sv_pos: Vector2 = _window_mouse_to_viewport(get_viewport().get_mouse_position())
	return _pick_creature_at_viewport(sv_pos, creatures)


func _creature_label(creature: Node) -> String:
	if creature is Fish:
		if creature.get("maturity") != null and creature.maturity == Fish.MATURITY_FRY:
			return "fish (fry)"
		return "fish"
	if creature is Shrimp:
		if creature.get("is_baby") != null and creature.is_baby:
			return "shrimp (baby)"
		return "shrimp"
	var scr: Script = creature.get_script()
	if scr != null and scr.resource_path.ends_with("snail.gd"):
		return "snail"
	return creature.name


var _portal_label_skip: int = 0

func _update_portal_pip() -> void:
	if camera == null or portal_container == null:
		return
	var was_open: bool = portal_container.visible
	if _follow_mode == FollowMode.OFF:
		portal_container.visible = false
		_sync_pigment_views()
		if was_open:
			_apply_hud_layout()
		return
	portal_container.visible = true
	_sync_pigment_views()
	if not was_open:
		_relayout_portal()

	var target_node: Node3D = _follow_target
	var has_target: bool = target_node != null and is_instance_valid(target_node)

	# The porthole magnifier shows whenever we're following; it tracks the target
	# (or shows the whole tank while awaiting a pick).
	if portal_display != null:
		portal_display.visible = true
		if _portal_mat != null:
			if has_target and camera.is_inside_tree() and target_node.is_inside_tree() \
					and not camera.is_position_behind(target_node.global_position):
				var screen_pt: Vector2 = camera.unproject_position(target_node.global_position)
				_portal_mat.set_shader_parameter("center_uv", Vector2(
					screen_pt.x / float(sub_viewport.size.x),
					screen_pt.y / float(sub_viewport.size.y)))
				_portal_mat.set_shader_parameter("zoom", _portal_zoom)
			elif not has_target:
				_portal_mat.set_shader_parameter("center_uv", Vector2(0.5, 0.5))
	if portal_hint != null:
		portal_hint.visible = not has_target
	if _portal_lineage_lbl != null:
		_portal_lineage_lbl.visible = has_target
	if _portal_stats_lbl != null:
		_portal_stats_lbl.visible = has_target
	if not has_target:
		if _portal_relation_lbl != null:
			_portal_relation_lbl.visible = false
		if _portal_name_lbl != null:
			_portal_name_lbl.text = tr("Select a creature")
		return

	# Refresh the name / lineage / stats at ~10 Hz (the magnifier tracks every
	# frame above).
	_portal_label_skip = (_portal_label_skip + 1) % 6
	if _portal_label_skip == 0:
		# Name — prefer the persistent display_name. When personality is
		# present we append an epithet ("Atlas the Bold") earned from the
		# top trait, so the player sees character at a glance.
		var c_name := ""
		if target_node.get("fish_name") != null and String(target_node.get("fish_name")) != "":
			c_name = String(target_node.get("fish_name"))
		elif target_node.get("shrimp_name") != null and String(target_node.get("shrimp_name")) != "":
			c_name = String(target_node.get("shrimp_name"))
		elif target_node.get("snail_name") != null and String(target_node.get("snail_name")) != "":
			c_name = String(target_node.get("snail_name"))
		elif target_node.get("_display_name") != null and String(target_node.get("_display_name")) != "":
			c_name = String(target_node.get("_display_name"))
		else:
			c_name = _creature_label(target_node).capitalize()
		var personality_v: Variant = target_node.get("personality")
		if personality_v is Dictionary and not (personality_v as Dictionary).is_empty():
			var stable_key: String = c_name
			if target_node.get("id") != null and String(target_node.get("id")) != "":
				stable_key = String(target_node.get("id"))
			var epithet: String = CreatureNaming.epithet_for_personality(
					personality_v, stable_key)
			if epithet != "":
				c_name = "%s %s" % [c_name, epithet]
		var spec_title := _creature_label(target_node).capitalize()
		if spec_title != "" and not c_name.to_lower().contains(spec_title.to_lower()):
			c_name = "%s · %s" % [c_name, spec_title]
		if _portal_name_lbl.text != c_name:
			_portal_name_lbl.text = c_name

		# Reflect favorite + presentation state on the overlay buttons.
		if _portal_fav_btn != null:
			var is_fav: bool = _sim != null and _sim.has_method("is_favorite") and _sim.is_favorite(target_node)
			_portal_fav_btn.text = "★" if is_fav else "☆"
		if _portal_mode_btn != null:
			_portal_mode_btn.text = "🎬" if _follow_mode == FollowMode.CINEMATIC else "⛶"
		
		# Lineage (Generation & Parents)
		var spec := _creature_label(target_node).capitalize()
		var gen := 0
		if target_node.get("generation") != null:
			gen = int(target_node.generation)
			
		var lin := "Founders"
		if target_node.get("parent_lineage") != null and String(target_node.get("parent_lineage")) != "":
			lin = String(target_node.get("parent_lineage"))
		_portal_lineage_lbl.text = tr("%s · Gen %d\nFrom: %s") % [spec, gen, lin]
		
		# Stats (Age, hunger, sex, and sterile flag)
		var age_str := ""
		if target_node.get("age") != null:
			var sec: float = target_node.age
			var m := int(sec / 60.0)
			var s := int(sec) % 60
			if m > 0:
				age_str = "%dm %ds" % [m, s]
			else:
				age_str = "%ds" % s
		else:
			age_str = "N/A"
			
		var hunger_val := 0.0
		if target_node.get("hunger") != null:
			hunger_val = float(target_node.hunger)
		var hunger_pct := int(clampf(hunger_val, 0.0, 1.0) * 100.0)
		
		var sex_str := ""
		if target_node.get("sex") != null:
			sex_str = " · Male" if target_node.sex == 0 else " · Female"
			
		var sterile_str := ""
		if target_node.get("sterile") != null and target_node.sterile:
			sterile_str = " · Sterile"
			
		var act: String = creature_activity_label(target_node)
		var act_prefix: String = (act + " · ") if act != "" else ""
		_portal_stats_lbl.text = tr("%sAge: %s · Hunger: %d%%%s%s") % [act_prefix, age_str, hunger_pct, sex_str, sterile_str]
		# Relationships — partner or top rival, resolved to a living name.
		if _portal_relation_lbl != null:
			var rel: String = _creature_relationship_line(target_node)
			_portal_relation_lbl.text = rel
			_portal_relation_lbl.visible = rel != ""
		# Lifetime journal — meals eaten, offspring sired. Only render when
		# the target carries a bio dict (added by the AIDirector pass).
		var bio_v: Variant = target_node.get("bio")
		if bio_v is Dictionary and not (bio_v as Dictionary).is_empty():
			var bio_d: Dictionary = bio_v
			var meals: int = int(bio_d.get("meals_eaten", 0))
			var kids: int = int(bio_d.get("offspring", 0))
			var fights: int = int(bio_d.get("fights_won", 0))
			var bio_parts: PackedStringArray = PackedStringArray()
			if meals > 0:
				bio_parts.append("%d %s" % [meals, "meal" if meals == 1 else "meals"])
			if kids > 0:
				bio_parts.append("%d %s" % [kids, "child" if kids == 1 else "children"])
			if fights > 0:
				bio_parts.append("%d %s won" % [fights, "fight" if fights == 1 else "fights"])
			if bio_parts.size() > 0:
				# Append to the existing stats line; the label is already
				# autowrap-disabled but the text overflow shows ellipsis,
				# which is fine — anyone curious can rescale the panel.
				_portal_stats_lbl.text += "\n" + " · ".join(bio_parts)


func _build_portal_info_ui() -> void:
	if portal_container == null:
		return
	portal_container.mouse_filter = Control.MOUSE_FILTER_STOP

	# Frosted-glass background — a shaded ColorRect behind everything, sized to
	# the card by _relayout_portal. Added FIRST so it draws behind the content.
	_portal_glass_bg = ColorRect.new()
	_portal_glass_bg.name = "PortalGlass"
	_portal_glass_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portal_glass_bg.color = Color(1, 1, 1, 1)
	_portal_glass_mat = ShaderMaterial.new()
	_portal_glass_mat.shader = load("res://shaders/glass_panel.gdshader")
	_portal_glass_bg.material = _portal_glass_mat
	portal_container.add_child(_portal_glass_bg)

	# Card content holder (margins inside the glass). The scaffold lives here.
	_portal_info_panel = MarginContainer.new()
	_portal_info_panel.name = "PortalCard"
	_portal_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portal_container.add_child(_portal_info_panel)

	# Porthole: reuse the magnifier TextureRect, pulled out of its scene slot so
	# the scaffold can place it. The hint label rides on top of the circle.
	if portal_display != null:
		if portal_display.get_parent() != null:
			portal_display.get_parent().remove_child(portal_display)
		portal_display.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		portal_display.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portal_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if portal_hint != null:
		if portal_hint.get_parent() != null:
			portal_hint.get_parent().remove_child(portal_hint)
		if portal_display != null:
			portal_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			portal_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			portal_display.add_child(portal_hint)
	if _portal_mat != null:
		_portal_mat.set_shader_parameter("border_color", Color(1, 1, 1, 0.3))
		if sub_viewport != null and sub_viewport.size.y > 0:
			_portal_mat.set_shader_parameter("aspect",
				float(sub_viewport.size.x) / float(sub_viewport.size.y))

	# Info labels (persisted; reparented per layout by _relayout_portal).
	_portal_info_vbox = VBoxContainer.new()
	_portal_info_vbox.add_theme_constant_override("separation", 2)
	_portal_info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_portal_name_lbl = Label.new()
	_portal_name_lbl.text = tr("Select a creature")
	PanelTheme.as_sans(_portal_name_lbl, PanelTheme.SIZE_ITEM, true)
	_portal_name_lbl.add_theme_color_override("font_color", Color8(240, 237, 229))
	_portal_name_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	_portal_name_lbl.tooltip_text = tr("Click to rename")
	_portal_name_lbl.gui_input.connect(_on_portal_name_input)
	_portal_info_vbox.add_child(_portal_name_lbl)

	_portal_lineage_lbl = Label.new()
	_portal_lineage_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PanelTheme.as_sans(_portal_lineage_lbl, PanelTheme.SIZE_CAPTION)
	_portal_lineage_lbl.add_theme_color_override("font_color", Color8(154, 160, 166))
	_portal_info_vbox.add_child(_portal_lineage_lbl)

	_portal_relation_lbl = Label.new()
	PanelTheme.as_serif_italic(_portal_relation_lbl, PanelTheme.SIZE_CAPTION)
	_portal_relation_lbl.add_theme_color_override("font_color", Color8(198, 184, 206))
	_portal_relation_lbl.visible = false
	_portal_info_vbox.add_child(_portal_relation_lbl)

	_portal_stats_lbl = Label.new()
	_portal_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PanelTheme.as_mono(_portal_stats_lbl, PanelTheme.SIZE_CAPTION)
	_portal_stats_lbl.add_theme_color_override("font_color", Color8(199, 203, 209))
	_portal_info_vbox.add_child(_portal_stats_lbl)

	# Controls (persisted; reparented per layout). + a layout-toggle button.
	_portal_ctrls = HBoxContainer.new()
	_portal_ctrls.alignment = BoxContainer.ALIGNMENT_CENTER
	_portal_ctrls.add_theme_constant_override("separation", 10)
	_portal_prev_btn = _make_portal_ctrl_btn("◀", "Previous creature (←)")
	_portal_prev_btn.pressed.connect(func(): cycle_follow(-1))
	_portal_ctrls.add_child(_portal_prev_btn)
	_portal_fav_btn = _make_portal_ctrl_btn("☆", "Favorite this creature")
	_portal_fav_btn.pressed.connect(_toggle_follow_favorite)
	_portal_ctrls.add_child(_portal_fav_btn)
	_portal_mode_btn = _make_portal_ctrl_btn("⛶", "Cinematic / picture-in-picture")
	_portal_mode_btn.pressed.connect(_toggle_follow_presentation)
	_portal_ctrls.add_child(_portal_mode_btn)
	_portal_layout_btn = _make_portal_ctrl_btn("▤", "Switch porthole layout")
	_portal_layout_btn.pressed.connect(_toggle_portal_layout)
	_portal_ctrls.add_child(_portal_layout_btn)
	_portal_next_btn = _make_portal_ctrl_btn("▶", "Next creature (→)")
	_portal_next_btn.pressed.connect(func(): cycle_follow(1))
	_portal_ctrls.add_child(_portal_next_btn)

	_relayout_portal()
	portal_container.visible = false


# Position + arrange the glass card for the current _portal_layout. The single
# authority for portal geometry (the responsive HUD layout calls this too).
func _relayout_portal() -> void:
	if portal_container == null or _portal_info_panel == null:
		return
	var above: bool = _portal_layout == PortalLayout.ABOVE
	var card_w: float = PanelTheme.PORTAL_CARD_W_ABOVE if above else PanelTheme.PORTAL_CARD_W
	var card_h: float = 330.0 if above else 176.0
	var port: float = 156.0 if above else 104.0

	_place_portal_card()
	# Keep the top stats chips from sliding under the card.
	_apply_hud_layout()

	if _portal_glass_bg != null:
		_portal_glass_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var cfg_glass := _cfg()
		var solid_glass := cfg_glass != null and int(cfg_glass.get("shader_perf_tier")) >= 2
		if solid_glass:
			_portal_glass_bg.material = null
			var solid := PanelTheme.BG
			_portal_glass_bg.color = Color(solid.r, solid.g, solid.b, 1.0)
		elif _portal_glass_mat != null:
			_portal_glass_bg.material = _portal_glass_mat
			_portal_glass_bg.color = Color(1, 1, 1, 1)
			_portal_glass_mat.set_shader_parameter("rect_px", Vector2(card_w, card_h))
			_portal_glass_mat.set_shader_parameter("radius_px", 18.0)
			_portal_glass_mat.set_shader_parameter("blur", 2.2)
			_portal_glass_mat.set_shader_parameter("tint", PanelTheme.glass_panel_tint())

	_portal_info_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portal_info_panel.add_theme_constant_override("margin_left", 16)
	_portal_info_panel.add_theme_constant_override("margin_right", 16)
	_portal_info_panel.add_theme_constant_override("margin_top", 14)
	_portal_info_panel.add_theme_constant_override("margin_bottom", 12)

	if portal_display != null:
		portal_display.custom_minimum_size = Vector2(port, port)

	var halign := HORIZONTAL_ALIGNMENT_CENTER if above else HORIZONTAL_ALIGNMENT_LEFT
	for lbl in [_portal_name_lbl, _portal_lineage_lbl, _portal_relation_lbl, _portal_stats_lbl]:
		if lbl != null:
			lbl.horizontal_alignment = halign
	if _portal_info_vbox != null:
		_portal_info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Detach persistent pieces from the previous scaffold, then rebuild it.
	for piece in [portal_display, _portal_info_vbox, _portal_ctrls]:
		if piece != null and piece.get_parent() != null:
			piece.get_parent().remove_child(piece)
	if _portal_scaffold != null and is_instance_valid(_portal_scaffold):
		_portal_scaffold.queue_free()

	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 8)
	if above:
		root.add_child(portal_display)
		root.add_child(_portal_info_vbox)
	else:
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 12)
		hb.add_child(portal_display)
		_portal_info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(_portal_info_vbox)
		root.add_child(hb)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(spacer)
	root.add_child(_portal_ctrls)
	_portal_info_panel.add_child(root)
	_portal_scaffold = root


# The follow card docks top-right, beside the rail - or, while a right-column
# panel is open, beside THAT panel. Where it would then land on the left
# column or the bottom band (narrow windows) it steps aside entirely and
# comes back when the column closes.
var _portal_hidden_by_layout: bool = false


func _portal_card_size() -> Vector2:
	var above: bool = _portal_layout == PortalLayout.ABOVE
	return Vector2(PanelTheme.PORTAL_CARD_W_ABOVE if above else PanelTheme.PORTAL_CARD_W,
		330.0 if above else 176.0)


func _place_portal_card() -> void:
	if portal_container == null or _ui_panels == null:
		return
	var regions: Dictionary = _ui_regions()
	var card_sz: Vector2 = _portal_card_size()
	var right_col: Rect2 = regions[HudLayout.RIGHT_COLUMN]
	var right_open: bool = _ui_panels.is_region_open(HudLayout.RIGHT_COLUMN)
	var left_open: bool = _ui_panels.is_region_open(HudLayout.LEFT_COLUMN)
	var right_edge: float = right_col.end.x
	if right_open:
		right_edge = right_col.position.x - HudLayout.GAP
		var rc: Control = _ui_panels.control_of(_ui_panels.open_in(HudLayout.RIGHT_COLUMN))
		if rc != null:
			right_edge = minf(right_edge, rc.get_global_rect().position.x - HudLayout.GAP)
	var r := Rect2(right_edge - card_sz.x, right_col.position.y, card_sz.x, card_sz.y)
	HudLayout.place(portal_container, r)
	var blocked: bool = r.position.x < 0.0 \
		or r.intersects(regions[HudLayout.BOTTOM_LEFT_STACK]) \
		or r.intersects(regions[HudLayout.BOTTOM_CENTRE]) \
		or (left_open and r.intersects(regions[HudLayout.LEFT_COLUMN]))
	if blocked:
		if portal_container.visible:
			portal_container.visible = false
			_portal_hidden_by_layout = true
	elif _portal_hidden_by_layout:
		_portal_hidden_by_layout = false
		if _follow_mode != FollowMode.OFF and _follow_target != null \
				and is_instance_valid(_follow_target):
			portal_container.visible = true


func _toggle_portal_layout() -> void:
	_portal_layout = PortalLayout.BESIDE if _portal_layout == PortalLayout.ABOVE else PortalLayout.ABOVE
	_relayout_portal()
	_update_portal_pip()


func _assign_creature_target(creature: Node3D) -> void:
	# Click/tap selects for the portal + inspector only. Never steal the
	# player's framing — cinematic push-in is opt-in via the portal 🎬 control
	# (or explicit cinema/favorite shortcuts). Inheriting CINEMATIC from an idle
	# screensaver tour used to zoom the main camera on every subsequent click.
	if _follow_mode == FollowMode.CINEMATIC:
		if _follow_saved_radius > 0.0:
			radius = _follow_saved_radius
			_apply_camera()
		_follow_saved_radius = 0.0
		_cinema_active = false
	follow_creature(creature, FollowMode.PIP)
	print_verbose("[walstad_loom] following %s" % _creature_label(creature))


func _pick_creature_at_click(screen_pos: Vector2, radius_px: float = PICK_RADIUS_PX_CLICK) -> Node3D:
	if _aquascape.is_active:
		return null
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE):
		return null
	if display == null or not display.get_global_rect().has_point(screen_pos):
		return null
	if _click_hits_interactive_hud(screen_pos):
		return null
	var sv_pos: Vector2 = _window_mouse_to_viewport(screen_pos)
	return _pick_creature_at_viewport(sv_pos, _gather_creatures(), radius_px)


func _click_targets_creature() -> bool:
	var picked: Node3D = _pick_creature_at_click(
		get_viewport().get_mouse_position(), PICK_RADIUS_PX_CLICK)
	if picked == null:
		return false
	_assign_creature_target(picked)
	return true


func _toggle_aquascape() -> void:
	if not _aquascape.is_active:
		_save_aquascape_camera()
	_aquascape.toggle()
	if not _aquascape.is_active:
		_restore_aquascape_camera()
	if _aquascape.is_active and _onboarding != null:
		var gp := _gamepad()
		var pad: bool = gp != null and gp.is_gamepad_active()
		_onboarding.show_mode_coachmark(
			"aquascape",
			"Aquascape mode",
			("LS aim · Cross place · L1/R1 tools · ○ or △ exit"
				if pad else
				"Scroll zooms · Shift+scroll build height · 1–4 views · F reset · B exit.")
		)
	_sync_aquascape_view_bar()
	_apply_panel_layout()
	_apply_hud_layout()


func _aquascape_workbench_left() -> float:
	return PanelTheme.EDGE_MARGIN + 92.0


func _aquascape_workbench_width() -> float:
	var vp_w: float = get_viewport().get_visible_rect().size.x
	if _is_mobile() or vp_w < PanelTheme.MOBILE_NARROW_W:
		return clampf(168.0, 152.0, 188.0)
	return PanelTheme.AQUASCAPE_WORKBENCH_W


func _sync_aquascape_chrome(_active: bool) -> void:
	_sync_aquascape_view_bar()
	_sync_feed_dock_visibility()
	_apply_panel_layout()
	_apply_hud_layout()
	_sync_rail_toggles()
	_sync_aquascape_pad_focus()


func _ensure_aquascape_view_bar() -> void:
	if _aquascape_view_bar != null:
		return
	_aquascape_view_bar = PanelContainer.new()
	_aquascape_view_bar.name = "AquascapeViewBar"
	_aquascape_view_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_aquascape_view_bar.visible = false
	PanelTheme.apply_aquascape_toolbar_chrome(_aquascape_view_bar)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	_aquascape_view_bar.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	margin.add_child(row)
	for vdef in [
		{"id": "top", "label": "Top", "key": "1"},
		{"id": "front", "label": "Front", "key": "2"},
		{"id": "side", "label": "Side", "key": "3"},
		{"id": "three_quarter", "label": "Persp", "key": "4"},
	]:
		var btn := Button.new()
		btn.text = "%s %s" % [vdef["label"], vdef["key"]]
		btn.tooltip_text = tr("Snap to %s view (%s)") % [String(vdef["label"]).to_lower(), vdef["key"]]
		btn.focus_mode = Control.FOCUS_NONE
		PanelTheme.style_compact_tool_button(btn, false)
		var view_id: String = String(vdef["id"])
		btn.pressed.connect(func(): _aquascape.snap_camera(view_id))
		row.add_child(btn)
	var reset_btn := Button.new()
	reset_btn.text = tr("Reset F")
	reset_btn.tooltip_text = tr("Restore default view (F)")
	reset_btn.focus_mode = Control.FOCUS_NONE
	PanelTheme.style_compact_tool_button(reset_btn, false)
	reset_btn.pressed.connect(func():
		_reset_camera_to_default()
		apply_camera_projection("perspective")
	)
	row.add_child(reset_btn)
	var sep := PanelTheme.make_hud_chip_divider()
	row.add_child(sep)
	var hint := Label.new()
	hint.text = tr("Scroll zoom · Shift+scroll plane · Q/E rotate")
	PanelTheme.as_mono(hint, PanelTheme.SIZE_CAPTION)
	hint.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	row.add_child(hint)
	add_child(_aquascape_view_bar)
	_aquascape_view_bar.z_index = 120


func _sync_aquascape_view_bar() -> void:
	_ensure_aquascape_view_bar()
	if _aquascape_view_bar == null:
		return
	var show: bool = _aquascape.is_active and not _immersive_mode
	_aquascape_view_bar.visible = show
	_sync_feed_dock()
	_sync_care_dock()
	if not show:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var bar_w: float = clampf(420.0, 320.0, vp.x * 0.42)
	var left: float = _aquascape_workbench_left() + _aquascape_workbench_width() + 12.0
	var top: float = PanelTheme.HUD_TOP + 2.0
	_aquascape_view_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_aquascape_view_bar.offset_left = left
	_aquascape_view_bar.offset_top = top
	_aquascape_view_bar.offset_right = left + bar_w
	_aquascape_view_bar.offset_bottom = top + PanelTheme.AQUASCAPE_VIEW_BAR_H


func _aquascape_undo() -> void:
	_aquascape.undo()


func _aquascape_redo() -> void:
	_aquascape.redo()


func _set_aquascape_fauna_hidden(hidden: bool) -> void:
	if _sim == null:
		return
	for p in _sim.plants:
		if is_instance_valid(p):
			p.visible = not hidden
	for f in _sim.fish:
		if is_instance_valid(f):
			f.visible = not hidden
	for s in _sim.shrimp:
		if is_instance_valid(s):
			s.visible = not hidden
	if _sim.get("snails_root") != null:
		var sr: Node = _sim.snails_root
		if sr != null:
			for c in sr.get_children():
				if is_instance_valid(c):
					c.visible = not hidden


func _begin_aquascape_drag(pos: Vector2) -> bool:
	return _aquascape.begin_drag(pos)


func _aquascape_place(mouse_pos: Vector2) -> void:
	_aquascape.place(mouse_pos)


func _drag_hardscape_piece(mouse_pos: Vector2) -> void:
	_aquascape.drag_hardscape(mouse_pos)


func _project_to_substrate(mouse_pos: Vector2) -> Vector3:
	return _aquascape.project_to_substrate(mouse_pos)


func _aquascape_to_save_arr() -> Array:
	return _aquascape.to_save_arr()


func _restore_aquascape(arr: Array) -> void:
	_aquascape.restore_from_save(arr)


func _refresh_aquascape_build_appearance() -> void:
	if _aquascape.has_method("refresh_build_appearance"):
		_aquascape.refresh_build_appearance()


func _aquascape_camera_snap(mode: String) -> void:
	if not _aquascape.is_active:
		return
	match mode:
		"top", "front", "side", "three_quarter", "low":
			apply_camera_preset(mode)


func _aquascape_import_continue() -> void:
	if _aquascape.has_method("continue_import"):
		_aquascape.continue_import()


func _maybe_open_aquascape_on_load() -> void:
	if ShowreelTour.is_active():
		return
	var cfg := _cfg()
	if cfg == null or not bool(cfg.get("aquascape_pending")):
		return
	cfg.aquascape_pending = false
	if not _aquascape.is_active:
		_toggle_aquascape()


# ---- Walkthrough hooks (called by walkthrough.gd) ----

func _maybe_start_walkthrough() -> void:
	if ShowreelTour.is_active():
		return
	var cfg := _cfg()
	if cfg == null:
		return
	if cfg.walkthrough_pending:
		cfg.walkthrough_pending = false
		if walkthrough_overlay != null and walkthrough_overlay.has_method("begin"):
			walkthrough_overlay.begin()
		return
	if not cfg.walkthrough_completed and int(cfg.walkthrough_step) > 0 \
			and walkthrough_overlay != null and walkthrough_overlay.has_method("resume_from_step"):
		walkthrough_overlay.resume_from_step(int(cfg.walkthrough_step))


func wt_pause_sim(on: bool) -> void:
	if _sim == null:
		return
	if on:
		if float(_sim.time_scale) > 0.0:
			TimeAuthority.set_base_scale(float(_sim.time_scale))
		TimeAuthority.push_pause(_sim, "walkthrough")
	else:
		TimeAuthority.pop_pause(_sim, "walkthrough")
	_sync_viewport_update_mode(_aquascape.is_active)
	_sync_speed_hud()


func wt_set_aquascape(on: bool) -> void:
	if _aquascape.is_active != on:
		_toggle_aquascape()


func wt_open_creator(kind_str: String) -> void:
	if creature_creator_panel != null and creature_creator_panel.has_method("open_to_kind"):
		creature_creator_panel.open_to_kind(kind_str)
	_sync_viewport_update_mode(_aquascape.is_active)


func wt_close_creator() -> void:
	if creature_creator_panel != null and creature_creator_panel.visible \
			and creature_creator_panel.has_method("close"):
		creature_creator_panel.close()
	_sync_viewport_update_mode(_aquascape.is_active)


func wt_counts() -> Dictionary:
	var d: Dictionary = {"fish": 0, "shrimp": 0, "snail": 0, "plant": 0}
	if _sim == null:
		return d
	d["fish"] = _sim.fish.size()
	d["shrimp"] = _sim.shrimp.size()
	d["plant"] = _sim.plants.size()
	var sr: Variant = _sim.get("snails_root")
	if sr != null and is_instance_valid(sr):
		var n: int = 0
		for c in (sr as Node).get_children():
			var scr: Script = c.get_script()
			if scr != null and scr.resource_path.ends_with("snail.gd"):
				n += 1
		d["snail"] = n
	return d


func wt_on_walkthrough_finish() -> void:
	if _onboarding != null:
		_onboarding.on_walkthrough_finish()


func wt_on_walkthrough_skip() -> void:
	if _onboarding != null:
		_onboarding.on_walkthrough_skip()


func wt_on_step_changed(step: int) -> void:
	if _onboarding != null:
		_onboarding.on_walkthrough_step_changed(step)


func _get_chip(key: String) -> Control:
	return _chips.get(key, null) as Control


func _pulse_chip(key: String) -> void:
	var chip: Control = _get_chip(key)
	if chip == null:
		return
	var tw := create_tween()
	tw.tween_property(chip, "modulate", Color(1.35, 1.2, 1.1, 1.0), 0.22)
	tw.tween_property(chip, "modulate", Color.WHITE, 0.35)



# Scroll wheel + creature clicks come through as events (not reliable via polling).
func _input(event: InputEvent) -> void:
	# Any input keeps the top HUD lit. Cheap, runs once per input event.
	if event is InputEventMouseMotion or event is InputEventMouseButton or \
			event is InputEventScreenTouch or event is InputEventScreenDrag or \
			event is InputEventKey or event is InputEventJoypadButton or \
			event is InputEventJoypadMotion or event is InputEventMagnifyGesture \
			or event is InputEventPanGesture:
		_notify_hud_input()

	# Global window controls: F11 / Alt+Enter / Cmd+Ctrl+F toggles fullscreen;
	# Cmd+Q / Ctrl+Q opens the quit confirmation dialog.
	if event is InputEventKey and event.pressed and not event.echo:
		var wkey: InputEventKey = event as InputEventKey
		var is_fs_shortcut: bool = wkey.keycode == KEY_F11 \
				or ((wkey.keycode == KEY_ENTER or wkey.keycode == KEY_KP_ENTER) and wkey.alt_pressed) \
				or (wkey.keycode == KEY_F and wkey.ctrl_pressed and wkey.meta_pressed)
		if is_fs_shortcut:
			_toggle_window_fullscreen()
			get_viewport().set_input_as_handled()
			return
		if wkey.keycode == KEY_Q and (wkey.meta_pressed or wkey.ctrl_pressed):
			_confirm_quit_game()
			get_viewport().set_input_as_handled()
			return

	if _intro_dialog_active():
		if event.is_action_pressed("ui_cancel") and not event.is_echo():
			if is_instance_valid(_guardian_consent_layer):
				var dialog := _guardian_consent_layer.find_child("GuardianMindOnboarding", true, false)
				if dialog != null:
					dialog.call("_on_header_close")
			elif is_instance_valid(_tutorial_overlay):
				_dismiss_tutorial_overlay(_tutorial_overlay)
			elif is_instance_valid(_coachmark_overlay):
				_show_coachmark_step(3)
			elif _onboarding != null:
				_onboarding.dismiss_card()
			get_viewport().set_input_as_handled()
		# Mouse/touch and ui_accept continue to Godot's GUI dispatch.
		return

	if _handle_gamepad_action(event):
		get_viewport().set_input_as_handled()
		return

	# Keeper say box: Esc clears + leaves the box (without also un-following
	# the fish on the polled Esc shortcut); Enter from nowhere focuses it.
	if event.is_action_pressed("ui_cancel") and _keeper_input_active():
		_keeper_say_edit.text = ""
		if _chat_recipient == 0:
			_tank_draft_explicit = false
		_keeper_say_edit.release_focus()
		_key_was_pressed[KEY_ESCAPE] = true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and ((event as InputEventKey).keycode == KEY_ENTER \
				or (event as InputEventKey).keycode == KEY_KP_ENTER) \
			and get_viewport().gui_get_focus_owner() == null and _keeper_say_available():
		_keeper_say_edit.grab_focus()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_cancel"):
		# The polled Esc shortcut (_handle_escape_key, via _process) runs later in
		# the same frame. Mark this press consumed so closing a panel doesn't also
		# pop the quit confirmation; an unconsumed Esc still reaches it.
		if _light_drag_kind != LightHandle.NONE:
			_cancel_light_drag()
			_key_was_pressed[KEY_ESCAPE] = true
			get_viewport().set_input_as_handled()
			return
		if _dismiss_blocking_overlays():
			_key_was_pressed[KEY_ESCAPE] = true
			get_viewport().set_input_as_handled()
			return

	if _handle_light_handle_input(event):
		get_viewport().set_input_as_handled()
		return

	# F resets the view. The polled shortcut is skipped while a finger is
	# down, and on iPad that is most of the time a keyboard is used.
	if event is InputEventKey and event.pressed and not event.echo \
			and not _typing_focus_in_ui():
		var fk: InputEventKey = event as InputEventKey
		if fk.keycode == KEY_F and not fk.ctrl_pressed and not fk.meta_pressed \
				and not fk.alt_pressed:
			_reset_camera_to_default()
			_key_was_pressed[KEY_F] = true
			get_viewport().set_input_as_handled()
			return
		if fk.keycode == KEY_HOME and not fk.ctrl_pressed and not fk.meta_pressed \
				and not fk.alt_pressed:
			_ease_camera_home()
			get_viewport().set_input_as_handled()
			return
		if _opening_active:
			_skip_opening()
			get_viewport().set_input_as_handled()
			return
		if fk.keycode == KEY_ESCAPE and _photo_framing:
			_exit_photo_mode()
			_key_was_pressed[KEY_ESCAPE] = true
			get_viewport().set_input_as_handled()
			return
	if _opening_active and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_skip_opening()
		get_viewport().set_input_as_handled()
		return
	if _photo_framing and event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT \
				and not _click_hits_interactive_hud(mb.position):
			_photo_pick_focus(mb.position)

	if event is InputEventKey and event.pressed and not event.echo \
			and not _typing_focus_in_ui():
		var ek: InputEventKey = event as InputEventKey
		if (ek.keycode == KEY_SLASH and ek.shift_pressed) or ek.keycode == KEY_QUESTION:
			_toggle_cheat_sheet()
			get_viewport().set_input_as_handled()
			return

	# ---- Touch events ----
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
		return
	if event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
		return

	# ---- macOS trackpad two-finger scroll ----
	# Godot's macOS backend routes a PRECISE scrolling device (a trackpad) to
	# InputEventPanGesture and only falls back to wheel buttons for a notched
	# mouse. Nothing consumed the pan gesture, which is why two fingers up and
	# down did nothing on a MacBook while the same motion on a mouse zoomed.
	#
	# Mapping, chosen to match what a trackpad user already expects from other
	# 3D viewers:
	#   two fingers up / down     → zoom (push in / pull out)
	#   two fingers left / right  → orbit yaw (spin the tank)
	#   Shift + two fingers       → pan, both axes
	if event is InputEventPanGesture:
		var pg: InputEventPanGesture = event as InputEventPanGesture
		if _click_hits_interactive_hud(pg.position):
			return
		_handle_pan_gesture(pg)
		get_viewport().set_input_as_handled()
		return

	# ---- macOS trackpad pinch (desktop; mobile uses ScreenDrag pinch) ----
	if event is InputEventMagnifyGesture:
		var mg: InputEventMagnifyGesture = event as InputEventMagnifyGesture
		if _click_hits_interactive_hud(mg.position):
			return
		if _mouse_over_porthole():
			# magnify > 1 → fingers apart → zoom in portal.
			_adjust_portal_zoom(clampf(mg.factor, 0.85, 1.18))
		else:
			# Pinch feeds the same budget as the wheel, so the two blend
			# instead of fighting for `radius`.
			_queue_zoom(CameraController.magnify_log_zoom(mg.factor), mg.position)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var wheel_mb: InputEventMouseButton = event as InputEventMouseButton
		if wheel_mb.pressed and (wheel_mb.button_index == MOUSE_BUTTON_WHEEL_UP \
				or wheel_mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _click_hits_interactive_hud(wheel_mb.position):
				return
			_zoom_from_scroll_event(wheel_mb)
			get_viewport().set_input_as_handled()
			return

	# ---- Mouse events (skip when touch is active) ----
	if _is_touch_active():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		# Short-click feed on LMB release (before the pressed branch).
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			# Shift + click (not drag) startles the fish. A Shift *drag* is a
			# camera pan, so this only fires when the pointer stayed put.
			if _shift_startle_armed and _drag_total < DRAG_DEADZONE_PX \
					and not _aquascape.is_active:
				_shift_startle_armed = false
				_startle_fish_near_tap(_drag_start)
				get_viewport().set_input_as_handled()
				return
			_shift_startle_armed = false
			# Short click on water → feed (on release, before _process polling).
			if not _aquascape.is_active and not is_pond_mode() \
					and not _press_skip_feed and _drag_button == MOUSE_BUTTON_LEFT \
					and _drag_mode == "orbit" and _drag_total < DRAG_DEADZONE_PX:
				if _drop_food_at_cursor(_drag_start):
					get_viewport().set_input_as_handled()
					return
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP \
					or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if _click_hits_interactive_hud(mb.position):
					return
				_zoom_from_scroll_event(mb)
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				# Clicks on the magnifier don't pick or drop food; a
				# double-click there promotes the follow to cinematic.
				if _mouse_over_portal_card():
					_press_skip_feed = true
					if mb.double_click and _mouse_over_porthole():
						_toggle_follow_presentation()
					return
				# Close chip popups on any click outside them (chips
				# themselves go through their own gui_input handler before
				# this runs, so taps that hit a chip never reach here).
				var closed_chip_popup: bool = false
				if _history_popup != null and _history_popup.visible \
						and not _history_popup.get_global_rect().has_point(mb.position):
					_history_popup.visible = false
					closed_chip_popup = true
				if _story_popup != null and _story_popup.visible \
						and not _story_popup.get_global_rect().has_point(mb.position):
					_story_popup.visible = false
					closed_chip_popup = true
				if _water_popup != null and _water_popup.visible \
						and not _water_popup.get_global_rect().has_point(mb.position):
					_water_popup.visible = false
					closed_chip_popup = true
				if _alert_popup != null and _alert_popup.visible \
						and not _alert_popup.get_global_rect().has_point(mb.position):
					_alert_popup.visible = false
					closed_chip_popup = true
				if closed_chip_popup:
					_chip_popup_key = ""
				if _rail_flyout != null and _rail_flyout.visible:
					var on_rail: bool = false
					for btn in _ordered_rail_buttons():
						if btn.get_global_rect().has_point(mb.position):
							on_rail = true
							break
					if not _rail_flyout.get_global_rect().has_point(mb.position) and not on_rail:
						_close_rail_flyout()
				if _notifications_panel != null and _notifications_panel.visible \
						and not _notifications_panel.get_global_rect().has_point(mb.position):
					var on_alerts_rail: bool = _rail_alerts_btn != null \
							and _rail_alerts_btn.get_global_rect().has_point(mb.position)
					if not on_alerts_rail:
						_close_notifications_panel()
						_sync_rail_toggles()
				if is_instance_valid(_light_panel) and _light_panel.visible \
						and not _light_panel.get_global_rect().has_point(mb.position) \
						and (not is_instance_valid(_light_btn) \
							or not _light_btn.get_global_rect().has_point(mb.position)) \
						and (_rail_appearance_btn == null \
							or not _rail_appearance_btn.get_global_rect().has_point(mb.position)):
					_close_light_panel()
				if _click_hits_interactive_hud(mb.position):
					_press_skip_feed = true
					_suppress_drag_until_release = true
					return
				# LMB on a creature → follow. Short click on water → feed. Shift+LMB → startle.
				# Never intercept clicks while Tank Designer is active so fish swimming
				# under the cursor cannot steal placement, selection, or sculpt drags.
				_press_skip_feed = false
				if not _aquascape.is_active:
					var picked: Node3D = _pick_creature_at_click(mb.position)
					if picked != null:
						_assign_creature_target(picked)
						_suppress_drag_until_release = true
						_press_skip_feed = true
					elif Input.is_key_pressed(KEY_SHIFT):
						# Deliberately NOT startling here. Shift is also the pan
						# modifier, and firing on press used to set
						# _suppress_drag_until_release, which killed the drag before
						# _process_mouse_input could start it — so Shift+drag pan
						# could never engage. The startle now fires on release only
						# if the pointer never left the deadzone, exactly like the
						# short-click feed above.
						_shift_startle_armed = true
						_press_skip_feed = true
					elif is_pond_mode() and _pond_surface_tap(mb.position):
						_suppress_drag_until_release = true
						_press_skip_feed = true


# ---- Touch gesture handlers ----

func _handle_screen_touch(ev: InputEventScreenTouch) -> void:
	_last_touch_event_msec = Time.get_ticks_msec()
	if ev.pressed:
		if _mobile_hud != null and _mobile_hud.has_method("notify_input"):
			_mobile_hud.notify_input()
		if _click_hits_interactive_hud(ev.position):
			_touches.erase(ev.index)
			_touch_prev.erase(ev.index)
			_orbiting = false
			_suppress_drag_until_release = true
			if _touches.is_empty():
				_touch_active = false
			return
		# Finger down.
		_touches[ev.index] = ev.position
		_touch_prev[ev.index] = ev.position
		_touch_active = true

		if _touches.size() == 1:
			# First finger: start tap / long-press timers.
			_tap_start_time = Time.get_ticks_msec() / 1000.0
			_tap_start_pos = ev.position
			_tap_moved = 0.0
			_long_press_fired = false
			_drag_committed = false

			# Edge-swipe from the right edge → opens settings. Only arm the
			# tracker if the touch starts very close to the screen's right
			# edge; the actual decision happens on lift in case the user
			# changes their mind mid-drag.
			var win_w: float = get_viewport().get_visible_rect().size.x
			if not _aquascape.is_active and ev.position.x >= win_w - EDGE_SWIPE_TRIGGER_PX:
				_edge_swipe_active = true
				_edge_swipe_start_x = ev.position.x

			# Aquascape: start painting immediately on touch-down (like LMB).
			if _aquascape.is_active:
				if _aquascape.begin_drag(ev.position):
					_drag_mode = "wood_drag"
				else:
					_drag_mode = "paint"
					_aquascape.begin_stroke()
					_aquascape.place(ev.position)
		elif _touches.size() == 2:
			# Second finger: record pinch baseline distance + angle.
			var positions: Array = _touches.values()
			var p0: Vector2 = positions[0] as Vector2
			var p1: Vector2 = positions[1] as Vector2
			_pinch_distance = p0.distance_to(p1)
			_pinch_angle = (p1 - p0).angle()
			# Cancel any pending tap / long-press — this is a multi-touch gesture.
			_long_press_fired = true
			# Cancel aquascape paint if we were in it — 2-finger means navigate.
			if _drag_mode == "paint":
				_drag_mode = ""
			_aquascape.end_drag()
			# Cancel any in-flight edge swipe — multi-touch overrides it.
			_edge_swipe_active = false
	else:
		# Finger up. Ignore lifts for fingers that never started on the tank
		# (e.g. a finger that tapped a HUD button) so they cannot fire water
		# taps or double-tap camera resets.
		if not _touches.has(ev.index):
			return
		if _touches.size() == 1:
			if is_pond_mode() and _pond_conduct_pts.size() >= 4:
				_finish_pond_conduct()

			# Check for completed edge-swipe gesture BEFORE tap detection so a
			# fast right-edge swipe cannot also feed or reset the camera.
			var edge_swiped: bool = false
			if _edge_swipe_active:
				var dx: float = _edge_swipe_start_x - ev.position.x
				_edge_swipe_active = false
				if dx >= EDGE_SWIPE_MIN_PX:
					_ui_toggle_side(UiPanelManager.SIDE_SETTINGS)
					_haptic(15)
					_long_press_fired = true
					edge_swiped = true

			# Last finger lifted: check for tap / double-tap.
			var elapsed: float = Time.get_ticks_msec() / 1000.0 - _tap_start_time
			var is_tap: bool = not edge_swiped and elapsed < TAP_MAX_TIME \
				and _tap_moved < TAP_MAX_MOVE and not _long_press_fired
			if is_tap:
				var now: float = Time.get_ticks_msec() / 1000.0
				# Double-tap check.
				if _last_tap_time > 0.0 \
						and (now - _last_tap_time) < DOUBLE_TAP_WINDOW \
						and ev.position.distance_to(_last_tap_pos) < DOUBLE_TAP_RADIUS:
					# Double-tap → reset camera. Short pulse confirms the snap.
					_reset_camera_to_default()
					_haptic(20)
					_last_tap_time = -1.0
					print_verbose("[walstad_loom] double-tap: reset camera")
				else:
					_last_tap_time = now
					_last_tap_pos = ev.position
					# Creature tap → follow; empty water tap → feed.
					if _touch_pick_creature(ev.position):
						_haptic(10)
					elif not _aquascape.is_active and not is_pond_mode():
						_drop_food_at_cursor(ev.position)
						_haptic(10)

			# End aquascape drag regardless of which finger lifted last.
			_aquascape.end_stroke()
			_aquascape.end_drag()
			_drag_mode = ""

		_touches.erase(ev.index)
		_touch_prev.erase(ev.index)
		if _touches.is_empty():
			_touch_active = false
			_pinch_distance = 0.0
			_pinch_angle = 0.0
			_edge_swipe_active = false


func _handle_screen_drag(ev: InputEventScreenDrag) -> void:
	_last_touch_event_msec = Time.get_ticks_msec()
	if not _touches.has(ev.index):
		return
	_touches[ev.index] = ev.position
	if _mobile_hud != null and _mobile_hud.has_method("notify_input"):
		_mobile_hud.notify_input()

	# Track cumulative movement for tap detection.
	if ev.index == 0:
		_tap_moved += ev.relative.length()
	
	if _touches.size() == 1:
		# Single-finger deadzone: don't orbit until the finger has moved
		# DRAG_DEADZONE_PX since touch-down. Below the deadzone we keep the
		# tap eligible; once crossed, the finger commits to navigation and
		# can't trigger a tap on lift. Paint / wood_drag are tool actions
		# and bypass the deadzone (they should fire on touch-down).
		if not _drag_committed and _tap_moved >= DRAG_DEADZONE_PX:
			_drag_committed = true
		var nav_committed: bool = _drag_committed \
				or _drag_mode == "paint" or _drag_mode == "wood_drag" or _drag_mode == "gumball"
		# ---- Single finger: orbit or aquascape paint ----
		if _aquascape.is_active:
			match _drag_mode:
				"paint":
					if _aquascape.can_paint():
						_aquascape.place(ev.position)
						_aquascape.mark_painted()
				"wood_drag":
					_aquascape.drag_hardscape(ev.position)
				_:
					if nav_committed:
						if is_pond_mode() and _current_projection_id == "top_down_ortho":
							_pan_target(ev.relative * (TOUCH_PAN_SENSITIVITY / PAN_MOUSE_SENSITIVITY))
							_pond_conduct_add(_project_to_surface(ev.position))
						else:
							yaw -= ev.relative.x * TOUCH_ORBIT_SENSITIVITY
							pitch -= ev.relative.y * TOUCH_ORBIT_SENSITIVITY
							pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
							_apply_camera()
		else:
			if nav_committed:
				if is_pond_mode() and _current_projection_id == "top_down_ortho":
					_pan_target(ev.relative * (TOUCH_PAN_SENSITIVITY / PAN_MOUSE_SENSITIVITY))
					_pond_conduct_add(_project_to_surface(ev.position))
				else:
					var stir_at: Vector3 = _open_water_point(ev.position) if _stir_wants() else INVALID_HIT
					if stir_at != INVALID_HIT:
						_stir_step(ev.position, maxf(ev.relative.length() / 900.0, 1.0 / 60.0))
					else:
						yaw -= ev.relative.x * TOUCH_ORBIT_SENSITIVITY
						pitch -= ev.relative.y * TOUCH_ORBIT_SENSITIVITY
						pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
						_apply_camera()
		
		_touch_prev[ev.index] = ev.position
	
	elif _touches.size() == 2:
		# ---- Two fingers: pan + pinch zoom + twist rotate ----
		_touch_prev[ev.index] = ev.position
		var positions: Array = _touches.values()
		var p0: Vector2 = positions[0] as Vector2
		var p1: Vector2 = positions[1] as Vector2

		# Pinch zoom: radius tracks the finger distance. The old formula
		# changed it by a fraction of a percent per frame, so a pinch
		# looked like it did nothing.
		var cur_dist: float = p0.distance_to(p1)
		if _pinch_distance > 10.0 and cur_dist > 10.0:
			_zoom_camera_by_factor(_pinch_distance / cur_dist)
		_pinch_distance = cur_dist

		# Twist: angle between the two fingers. Apply the delta to yaw so a
		# clockwise twist rotates the view clockwise (matches Maps/photo
		# viewers). Skip the very first frame after the second finger lands
		# because the previous angle was set on touch-down with both fingers
		# already in place.
		var cur_angle: float = (p1 - p0).angle()
		var angle_delta: float = cur_angle - _pinch_angle
		# Wrap to [-PI, PI] so a 359→1 jump becomes a small +2° delta.
		if angle_delta > PI:
			angle_delta -= TAU
		elif angle_delta < -PI:
			angle_delta += TAU
		# Only act on substantial twists so accidental hand jitter doesn't
		# spin the view while the user just wants to pan/zoom.
		if absf(angle_delta) > 0.005 and absf(angle_delta) < 0.5:
			yaw -= angle_delta * TWIST_SENSITIVITY
			_apply_camera()
		_pinch_angle = cur_angle

		# 2-finger pan: average of both deltas.
		if _touch_prev.size() == 2:
			var avg_delta: Vector2 = ev.relative * 0.5  # approximate
			_pan_target(avg_delta * (TOUCH_PAN_SENSITIVITY / PAN_MOUSE_SENSITIVITY))


func _touch_pick_creature(screen_pos: Vector2) -> bool:
	if display == null or sub_viewport == null:
		return false
	var sv_pos: Vector2 = _window_mouse_to_viewport(screen_pos)
	var creatures: Array = _gather_creatures()
	var picked: Node3D = _pick_creature_at_viewport(sv_pos, creatures)
	if picked != null:
		_assign_creature_target(picked)
		print_verbose("[walstad_loom] touch-tap: picked %s" % _creature_label(picked))
		return true
	if _follow_mode != FollowMode.OFF:
		clear_follow()
		print_verbose("[walstad_loom] touch-tap: cleared follow")
	return false


# ---- Mobile UI setup ----

# Footer geometry, re-applied on every viewport resize. Kept separate from
# _setup_footer_bar (which also does one-shot styling + signal wiring) because
# a portrait<->landscape flip changes the safe-area inset under the bar.
func _apply_footer_layout() -> void:
	if footer_bar == null:
		return
	var pad: Vector4 = _safe_pad()
	footer_bar.offset_left = PanelTheme.EDGE_MARGIN + pad.x
	footer_bar.offset_right = -(PanelTheme.EDGE_MARGIN + pad.z)
	# The bar's content decides its height (56 px, not the 48 the constant
	# used to say — the difference hung 8 px off the bottom of the screen).
	var fh: float = maxf(PanelTheme.FOOTER_HEIGHT, footer_bar.get_combined_minimum_size().y)
	footer_bar.offset_top = -(fh + pad.w)
	footer_bar.offset_bottom = -pad.w


func _setup_footer_bar() -> void:
	if footer_bar == null:
		return
	footer_bar.add_theme_stylebox_override("panel", PanelTheme.make_footer_bar_style())
	_apply_footer_layout()
	var margin: MarginContainer = footer_bar.get_node_or_null("Margin") as MarginContainer
	if margin != null:
		margin.add_theme_constant_override("margin_left", 12)
		margin.add_theme_constant_override("margin_right", 12)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
	if controls_hint != null:
		controls_hint.label_settings = null
		PanelTheme.apply_font(controls_hint, PanelTheme.FONT_MONO, PanelTheme.SIZE_SMALL)
		controls_hint.add_theme_color_override("font_color", PanelTheme.DIM_FG)
		controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		controls_hint.clip_text = false
		# Keybind strip dirties every screenshot — hide by default (#178).
		controls_hint.visible = false
		controls_hint.modulate.a = 0.0


func _setup_speed_hud() -> void:
	_mobile_hud = get_node_or_null("MobileHUD")
	if _mobile_hud == null:
		return
	if _mobile_hud.has_signal("pause_pressed"):
		if not _mobile_hud.pause_pressed.is_connected(_toggle_pause):
			_mobile_hud.pause_pressed.connect(_toggle_pause)
	if _mobile_hud.has_signal("speed_pressed"):
		if not _mobile_hud.speed_pressed.is_connected(_set_time_scale):
			_mobile_hud.speed_pressed.connect(_set_time_scale)


func _sync_speed_hud() -> void:
	if _mobile_hud != null and _sim != null and _mobile_hud.has_method("sync_time_scale"):
		var ts: float = float(_sim.time_scale)
		_mobile_hud.sync_time_scale(ts, TimeAuthority.base_scale())
	_refresh_pause_chrome()


func _setup_mobile_ui() -> void:
	# Enlarge all header toggle buttons so they're finger-friendly (≥48×48dp).
	var toggle_buttons: Array[Button] = []
	if settings_toggle != null: toggle_buttons.append(settings_toggle)
	if render_toggle != null: toggle_buttons.append(render_toggle)
	if sound_toggle != null: toggle_buttons.append(sound_toggle)
	if adopt_toggle != null: toggle_buttons.append(adopt_toggle)
	if creature_creator_toggle != null: toggle_buttons.append(creature_creator_toggle)
	if aquascape_toggle != null: toggle_buttons.append(aquascape_toggle)
	if portal_toggle != null: toggle_buttons.append(portal_toggle)
	if library_toggle != null: toggle_buttons.append(library_toggle)
	if notifications_toggle != null: toggle_buttons.append(notifications_toggle)
	for btn in toggle_buttons:
		btn.custom_minimum_size = Vector2(52, 52)
		btn.add_theme_font_size_override("font_size", 18)
	_apply_rail_button_labels(true)
	_sync_rail_toggles()
	_apply_rail_dock_layout()
	
	# Update the controls hint to show touch gestures instead of keyboard.
	_refresh_controls_hint()
	
	# Wire up mobile-only MobileHUD actions (speed dock wired in _setup_speed_hud).
	_mobile_hud = get_node_or_null("MobileHUD")
	if _mobile_hud != null:
		if _mobile_hud.has_signal("photo_pressed"):
			_mobile_hud.connect("photo_pressed", _toggle_photo_mode)
		if _mobile_hud.has_signal("undo_pressed"):
			_mobile_hud.connect("undo_pressed", _aquascape_undo)
		if _mobile_hud.has_signal("water_pressed"):
			_mobile_hud.connect("water_pressed", _on_care_water_pressed)
		if _mobile_hud.has_signal("filter_pressed"):
			_mobile_hud.connect("filter_pressed", _on_care_filter_pressed)
		if _mobile_hud.has_signal("aquascape_tool_pressed"):
			_mobile_hud.connect("aquascape_tool_pressed", func(tool: String):
				_aquascape.set_tool(tool))
		if _mobile_hud.has_signal("build_plane_pressed"):
			_mobile_hud.connect("build_plane_pressed", func(delta: float):
				_aquascape.adjust_build_plane(delta * TerrainVoxelGrid.CELL_SIZE))
		if _mobile_hud.has_signal("camera_views_pressed"):
			_mobile_hud.connect("camera_views_pressed", _toggle_camera_views_panel)
		if _mobile_hud.has_signal("residents_pressed"):
			_mobile_hud.connect("residents_pressed", _toggle_residents_panel)

	# Show the first-launch gesture tutorial on top of everything else.
	# Defers a frame so the panel doesn't fight with other mobile-setup
	# layout passes for size/anchor positioning.
	call_deferred("_maybe_show_tutorial")


func _handheld_now() -> Dictionary:
	var cfg := _cfg()
	if cfg == null or not bool(cfg.get("photo_handheld")):
		return {"pos": Vector3.ZERO, "roll": 0.0}
	var amp: float = CameraController.handheld_amplitude(radius)
	if amp <= 0.0001:
		return {"pos": Vector3.ZERO, "roll": 0.0}
	return CameraController.handheld_offset(Time.get_ticks_msec() * 0.001, amp)


func _apply_camera(cinematic_follow: bool = false) -> void:
	if camera == null:
		return
	if _current_projection_id == "perspective":
		if cinematic_follow and _follow_mode == FollowMode.CINEMATIC:
			# HOLISTIC #024 — allow closer than hero floor so fry stay readable.
			var cfg_cf := _cfg()
			var span_cf: float = 8.0
			if cfg_cf != null:
				span_cf = maxf(float(cfg_cf.get("tank_half_w")),
					float(cfg_cf.get("tank_half_d")) * 0.85)
			var floor_cf: float = CameraController.follow_radius_floor(
				_follow_subject_height(_follow_target), span_cf)
			radius = clampf(radius, floor_cf, MAX_RADIUS)
		else:
			radius = _clamp_radius_to_frame(radius)
	var hero_yaw: float = yaw + CameraController.breathing_yaw(
		Time.get_ticks_msec() * 0.001, AccessibilityRuntime.reduced_motion_enabled())
	var hero_pitch: float = pitch
	var mc := AppServices.music_context()
	if mc != null and mc.has_method("hero_camera_bias"):
		var hb: Dictionary = mc.hero_camera_bias()
		var hb_blend: float = float(hb.get("blend", 0.0))
		if hb_blend > 0.01:
			hero_yaw += float(hb.get("yaw", 0.0)) * hb_blend
			hero_pitch = clampf(hero_pitch + float(hb.get("pitch", 0.0)) * hb_blend, MIN_PITCH, MAX_PITCH)
	# Clamp target to a generous bounding box every time we apply. This is
	# the single convergence point for pan / WASD / follow-cam — clamping
	# here means a stray big delta from any of those paths can't push the
	# target through the camera (breaking `look_at`) or to ±∞.
	target = CameraController.elastic_target(target)
	var pos: Vector3 = CameraController.eye_position(target, hero_yaw, hero_pitch, radius)
	# Pixel-snap camera: round the eye position to multiples of the
	# world-space size of a single render pixel. Eliminates the sub-pixel
	# jitter you see on swimming fish when the camera is drifting.
	# world_per_pixel ≈ 2·tan(fov/2)·radius / render_height
	var cfg := _cfg()
	var held := _handheld_now()
	var held_pos: Vector3 = held.get("pos", Vector3.ZERO) as Vector3
	pos += held_pos
	var pixel_look := cfg != null and _RenderLook.resolve_id(String(cfg.get("render_look"))) == "pixel"
	var snap_orbit := CameraController.slow_orbit_pixel_snap(pixel_look, _auto_orbit, AUTO_ORBIT_SPEED)
	if cfg != null and sub_viewport != null and (bool(cfg.get("pixel_snap_camera")) or snap_orbit):
		var fov_rad: float = deg_to_rad(float(camera.fov))
		var rh: float = maxf(64.0, float(sub_viewport.size.y))
		var wpp: float = 2.0 * tan(fov_rad * 0.5) * radius / rh
		# HOLISTIC #027 — only snap when the eye has settled; continuous slow
		# pans stay continuous (stable screen-space stepping when stopped).
		# BEAUTY_2000 #0534 — slow auto-orbit in the pixel look snaps anyway,
		# so tank edges step by whole pixels instead of crawling.
		if _cam_eye_prev != Vector3.INF:
			_cam_eye_speed = pos.distance_to(_cam_eye_prev) / maxf(get_process_delta_time(), 0.0001)
		_cam_eye_prev = pos
		var snap_speed := 0.0 if snap_orbit else _cam_eye_speed
		pos = CameraController.pixel_snap_eye(pos, wpp, snap_speed)
	else:
		_cam_eye_prev = Vector3.INF
		_cam_eye_speed = 0.0
	camera.global_position = pos
	camera.look_at(target, Vector3.UP)
	var roll := float(held.get("roll", 0.0))
	if cfg != null and _photo_framing:
		roll += deg_to_rad(float(cfg.get("photo_horizon_roll_deg")))
	if absf(roll) > 0.00001:
		camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), roll)


# Pan: slide the orbit target perpendicular to the view direction. Mouse
# motion delta is in screen pixels; we convert to world units using the
# camera basis. Pan speed scales with radius so the world doesn't "fly past"
# at far zooms or feel sticky when zoomed in close. Mouse-right drag moves
# the world the same way (i.e. target goes LEFT under the camera).
func _pan_target(delta: Vector2) -> void:
	if camera == null:
		return
	# Dragging RIGHT pushes the scene right (target moves left). The basis
	# right/up + radius-scaled sensitivity math lives in CameraController.
	var basis: Basis = camera.global_transform.basis
	target = CameraController.pan_target(target, delta, basis.x, basis.y, radius, _pan_sens())
	# `target` is clamped to a sane box inside `_apply_camera()` (every
	# update path calls through there, so the clamp lives at the single
	# convergence point).
	# Clear follow-cam when the user manually pans - they're taking control back.
	_abandon_panel_framing()
	_release_cinematic_follow()
	_apply_camera()


# Keep the diagnostic log's tank context current (BROAD_DIRECTIONS #5), so an
# exported report says which tank, preset and population were live. Rides the
# existing 1 Hz stats signal rather than adding a timer.
func _refresh_applog_context(stats: Dictionary) -> void:
	var lg: Node = AppServices.app_log()
	if lg == null or not lg.has_method("set_context"):
		return
	var ctx: Dictionary = {
		"fish": int(stats.get("fish_total", 0)),
		"plants": int(stats.get("plants_alive", 0)),
		"shrimp": int(stats.get("shrimp_total", 0)),
		"snails": int(stats.get("snails_total", 0)),
		"max_generation": int(stats.get("max_generation", 0)),
		"dissolved_o2": "%.2f" % float(stats.get("dissolved_o2", 0.0)),
		"ammonia": "%.3f" % float(stats.get("ammonia", 0.0)),
	}
	var saves: Node = AppServices.tank_saves()
	if saves != null:
		ctx["tank_slot"] = int(saves.active_slot)
	var cfg: Node = _cfg()
	if cfg != null:
		ctx["preset"] = String(cfg.tank_preset)
		ctx["substrate"] = String(cfg.substrate_type)
	if _sim != null:
		ctx["time_scale"] = "%.2f" % float(_sim.time_scale)
		if _sim.has_method("sim_day_label"):
			ctx["sim_day"] = _sim.sim_day_label()
	lg.set_context(ctx)


func _on_stats_changed(stats: Dictionary) -> void:
	_refresh_applog_context(stats)
	_stats = stats
	_render_header()
	_apply_ecology_hud_layout()
	_refresh_cycle_banner()
	_collect_story_notifications()
	_collect_water_alert_notifications()
	_push_telemetry_to_js()
	if _onboarding != null:
		_onboarding.bind_sim(_sim)
		_onboarding.on_stats(stats)


func _on_eco_event(kind: String, text: String, severity: int) -> void:
	if _onboarding != null:
		_onboarding.on_eco_event(kind, text)
	var sev: String = NOTIF_SEVERITY_INFO
	if severity >= 2:
		sev = NOTIF_SEVERITY_CRITICAL
	elif severity >= 1:
		sev = NOTIF_SEVERITY_IMPORTANT
	var title: String = "Ecosystem"
	match kind:
		"cycle":
			title = "Tank cycle"
		"reef":
			title = "Reef"
		"trophic", "population":
			title = "Food web"
		"flora":
			title = "Flora"
	_push_notification(kind, sev, title, text, severity >= 2)


# Web-only: forward the current stats snapshot to the host page so it can
# POST it to the headless launcher's /telemetry endpoint. No-op on native
# builds (no JavaScriptBridge there). The injected page-side shim defines
# window.__walstadLoomPushStats; if we're hosted somewhere else, this just
# silently does nothing.
func _push_telemetry_to_js() -> void:
	if not OS.has_feature("web"):
		return
	var payload: Dictionary = _stats.duplicate()
	if _sim != null:
		payload["time_scale"] = float(_sim.time_scale)
		payload["day_phase"] = float(_sim.day_phase)
		payload["tank_seed"] = int(_sim.tank_seed)
		# Effective sim tick rate. SimDriver runs the inner loop at SIM_HZ
		# but multiplies the incoming delta by time_scale, so the *observed*
		# tick rate scales with it. Pause => 0.
		payload["sim_fps"] = float(_sim.SIM_HZ) * float(_sim.time_scale)
	payload["render_fps"] = float(Engine.get_frames_per_second())
	# Use compact JSON; the host shim parses it as a plain JS object.
	var body: String = JSON.stringify(payload)
	# eval(code, use_global_execution_context). Global context is what we
	# want. The shim defined window.__walstadLoomPushStats at top level.
	JavaScriptBridge.eval(
		"if (window.__walstadLoomPushStats) { window.__walstadLoomPushStats(" + body + "); }",
		true,
	)


func _update_hud(_mouse_pos: Vector2, _any_btn: bool) -> void:
	# Header re-rendered on stats_changed; nothing per-frame.
	pass


# Chip layout: a row of icon-prefixed metric cards in the top-center StatsBar
# panel. Each chip is pre-built once in _build_hud_chips() and updated in
# place here. Warnings (low O₂, algae outbreak, paused, etc.) re-tint the
# affected chip without rebuilding it. Visibility per-chip is driven by
# _apply_hud_layout() — compact breakpoints hide secondary chips.
var _last_state_value: String = ""
var _last_state_sub: String = ""

# Lightweight per-frame refresh of just the speed / day-phase chip. Computes the
# two short strings the state chip shows and only repaints the chip when they
# change — so a paused or steady-speed tank does zero UI work on idle frames,
# while a speed nudge or phase rollover still updates instantly.
func _refresh_state_chip() -> void:
	_sync_day_clock()
	if _chips.is_empty():
		return
	var state_value: String = "1×"
	var state_sub: String = "—"
	var state_warn: bool = false
	if _sim != null:
		var ts: float = float(_sim.time_scale)
		var pace: float = ts if ts > 0.0 else TimeAuthority.base_scale()
		if ts == 0.0:
			state_value = "⏸"
			if not is_equal_approx(pace, 1.0):
				state_value = "⏸ %s×" % pace
			state_warn = true
		elif is_equal_approx(ts, 1.0):
			state_value = "1×"
		else:
			state_value = "%s×" % ts
		state_sub = _day_label(float(_sim.day_phase))
	if state_value == _last_state_value and state_sub == _last_state_sub:
		return
	_last_state_value = state_value
	_last_state_sub = state_sub
	_update_chip("state", state_value, state_sub, true, state_warn)


func _fauna_age_sub(adults: int, juveniles: int, fry: int, total: int, cap: int) -> String:
	var ages: String = "%dA" % adults
	if juveniles > 0:
		ages += " %dJ" % juveniles
	if fry > 0:
		ages += " %dF" % fry
	if cap > 0:
		return "%s · %d/%d" % [ages, total, cap]
	return ages


func _render_header() -> void:
	if _chips.is_empty():
		return

	var fish_total: int = int(_stats.get("fish_total", 0))
	var fish_adults: int = int(_stats.get("fish_adults", 0))
	var fish_juveniles: int = int(_stats.get("fish_juveniles", 0))
	var fish_fry: int = int(_stats.get("fish_fry", 0))
	var shrimp_total: int = int(_stats.get("shrimp_total", 0))
	var shrimp_adults: int = int(_stats.get("shrimp_adults", 0))
	var shrimp_juveniles: int = int(_stats.get("shrimp_juveniles", 0))
	var shrimp_fry: int = int(_stats.get("shrimp_fry", 0))
	var snail_total: int = int(_stats.get("snails_total", 0))
	var snail_adults: int = int(_stats.get("snails_adults", 0))
	var snail_babies: int = int(_stats.get("snails_babies", 0))
	var algae: int = int(_stats.get("algae_clusters", 0))
	var plants: int = int(_stats.get("plants_alive", 0))
	var biomass: int = int(_stats.get("plant_total_biomass", 0))
	var waste: int = int(_stats.get("waste_particles", 0))
	var o2: float = float(_stats.get("dissolved_o2", 1.0))
	var o2_pct: int = int(round(o2 * 100.0))
	var distinct_morphs: int = int(_stats.get("morph_distinct", 0))

	# State chip: speed indicator + day phase.
	var state_value: String = "1×"
	var state_sub: String = "—"
	var state_warn: bool = false
	if _sim != null:
		var ts: float = float(_sim.time_scale)
		if ts == 0.0:
			state_value = "⏸"
			state_warn = true
		elif is_equal_approx(ts, 1.0):
			state_value = "1×"
		else:
			# GDScript's `%` operator doesn't accept `%g` (Python-style auto
			# precision) — using it threw a String formatting error on every
			# stats tick once the player nudged time_scale off 1×. `%s` calls
			# str() on the value, which renders cleanly: 4.0 → "4", 1.5 → "1.5".
			state_value = "%s×" % ts
		state_sub = _day_label(float(_sim.day_phase))
		var day_l: String = String(_stats.get("sim_day_label", ""))
		if not day_l.is_empty():
			state_sub = "%s · %s" % [day_l, state_sub]
	_update_chip("state", state_value, state_sub, true, state_warn)

	# Fauna chips. On compact layout the shrimp+snails chips are hidden and
	# the "fish" chip shows the grand fauna total instead.
	# Carrying-capacity readout: fish/cap with warn-tint when over cap.
	# Pulled from SimDriver.fish_carrying_capacity() via the stats dict.
	var fish_cap: int = int(_stats.get("fish_carrying_capacity", 0))
	var stocking_ratio: float = float(_stats.get("fish_stocking_ratio", 0.0))
	var over_cap: bool = stocking_ratio > 1.05
	var fauna_compact: bool = _hud_layout == "compact"
	if fauna_compact:
		var fauna_total: int = fish_total + shrimp_total + snail_total
		var compact_sub: String = "fauna"
		if fish_cap > 0:
			compact_sub = "%d/%d cap" % [fish_total, fish_cap]
		_update_chip("fish", str(fauna_total), compact_sub, true, over_cap)
	else:
		var fish_sub: String
		if fish_total <= 0:
			fish_sub = "none"
		elif fish_cap > 0:
			fish_sub = _fauna_age_sub(fish_adults, fish_juveniles, fish_fry, fish_total, fish_cap)
		else:
			fish_sub = _fauna_age_sub(fish_adults, fish_juveniles, fish_fry, fish_total, 0)
		_update_chip("fish", str(fish_total), fish_sub, true, over_cap)
		_update_chip("shrimp", str(shrimp_total),
			_fauna_age_sub(shrimp_adults, shrimp_juveniles, shrimp_fry, shrimp_total, 0)
				if shrimp_total > 0 else "no shrimp",
			true, false)
		_update_chip("snails", str(snail_total),
			("%d adults · %d babies" % [snail_adults, snail_babies]) if snail_total > 0 else "no snails",
			true, false)

	# Flora chip.
	var flora_sub: String = HudController.flora_chip_subtitle(_stats)
	var flora_warn: bool = float(_stats.get("bloom_intensity", 0.0)) >= 0.40
	_update_chip("flora", str(plants), flora_sub, true, flora_warn)

	# Water chip — during cycle mode the phase is primary; O₂ moves to sublabel.
	var water_primary: String = HudController.water_chip_primary(_stats)
	var water_sub: String = HudController.water_chip_subtitle(_stats)
	var water_warn: bool = HudController.water_chip_warn(_stats)
	_update_chip("water", water_primary, water_sub, true, water_warn)

	# Morphs chip — only meaningful once speciation has produced variants.
	_update_chip("morphs", "+%d" % distinct_morphs, "morphs", distinct_morphs > 0, false)

	# Mood chip — aggregate tank vibe across O₂, biomass, algae, waste.
	# Weights tuned so a healthy planted tank reads as "thriving" and a
	# crashed one as "🚨", with a clear in-between band so the chip
	# changes meaningfully as the tank trends rather than flipping at
	# one threshold. Mood is computed here rather than on sim_driver so
	# it can read the same _stats snapshot already in scope.
	var ammonia: float = float(_stats.get("ammonia", 0.0))
	var mood: float
	if not not _stats.get("is_saltwater", false):
		var bleach: float = float(_stats.get("reef_bleach_level", 0.0))
		var alk: float = float(_stats.get("alkalinity_proxy", 8.0))
		var warmth: float = float(_stats.get("effective_warmth", 0.55))
		mood = 0.35 * o2 \
			+ 0.28 * clampf(1.0 - bleach, 0.0, 1.0) \
			+ 0.20 * clampf((alk - 6.8) / 1.4, 0.0, 1.0) \
			+ 0.17 * clampf(1.0 - maxf(0.0, warmth - 0.78) * 3.2, 0.0, 1.0)
	else:
		mood = 0.30 * o2 \
			+ 0.30 * clampf(float(biomass) / 600.0, 0.0, 1.0) \
			+ 0.20 * clampf(1.0 - float(algae) / 60.0, 0.0, 1.0) \
			+ 0.20 * clampf(1.0 - float(waste) / 100.0, 0.0, 1.0) \
			- clampf(ammonia * 0.25, 0.0, 0.35)
	mood = clampf(mood, 0.0, 1.0)
	var mood_glyph: String
	if mood >= 0.78:
		mood_glyph = "🙂"
	elif mood >= 0.55:
		mood_glyph = "😌"
	elif mood >= 0.32:
		mood_glyph = "😟"
	else:
		mood_glyph = "🚨"
	_update_chip("mood", mood_glyph, OnboardingLegibility.mood_driver(_stats, mood), true, mood < 0.32)

	# Alert chip — surfaces the most pressing problem so a glance reveals trouble.
	var has_alert: bool = false
	var alert_value: String = "!"
	var alert_sub: String = ""
	# Thresholds match `_collect_water_alert_notifications` / `_current_alert_kind`
	# so the chip and Critical toast agree on when trouble starts.
	if o2_pct < 42:
		has_alert = true
		alert_sub = "low O₂"
	elif algae > 20:
		has_alert = true
		alert_value = "%d" % algae
		alert_sub = "algae"
	elif waste > 30:
		has_alert = true
		alert_value = "%d" % waste
		alert_sub = "waste"
	elif float(_stats.get("nitrite", 0.0)) >= 0.30:
		has_alert = true
		alert_value = "NO₂"
		alert_sub = "nitrites"
	elif float(_stats.get("ammonia", 0.0)) >= 0.35:
		has_alert = true
		alert_value = "NH₃"
		alert_sub = "ammonia"
	elif float(_stats.get("reef_bleach_level", 0.0)) >= 0.35:
		has_alert = true
		alert_value = "bleach"
		alert_sub = "corals"
	_update_chip("alert", alert_value, alert_sub, has_alert, has_alert, o2_pct < 42)

	# Aquascape mode replaces the state chip's sublabel with the tool name so
	# the player sees the active tool at a glance.
	if _aquascape.is_active:
		_update_chip("state", "AQUA", _aquascape_tool_label(), true, false)
	_fit_stat_chips()


func _aquascape_tool_label() -> String:
	match _aquascape.tool:
		"aquasoil", "dirt":
			return "SOIL"
		"sand":
			return "SAND r%d" % _aquascape.brush_radius
		"gravel":
			return "GRVL r%d" % _aquascape.brush_radius
		"peat":
			return "PEAT"
		"stone":
			return "STONE"
		"wood":
			return "WOOD"
		"dig":
			return "DIG r%d" % _aquascape.brush_radius
		"trim":
			return "TRIM"
		"block":
			return "BLOCK y%.1f" % _aquascape.build_plane_y
		"eraser":
			return "ERASE"
		"object":
			return "OBJ %s" % _aquascape.selected_object_id
		"eyedropper":
			return "PICK"
		"line":
			return "LINE"
		"box":
			return "BOX"
		"paste":
			return "PASTE"
		"select":
			return "SELECT"
		"lava_rock", "white_sand", "dark_soil", "clay", "crushed_coral":
			return _aquascape.tool.to_upper().replace("_", " ")
		"smooth", "raise", "fill", "grad":
			return _aquascape.tool.to_upper()
	return _aquascape.tool.to_upper()


# Build the chip widgets inside the StatsBar's HBox. Called once from _ready
# after the scene is set up. Each chip is a PanelContainer with a category-
# tinted left border, an emoji/glyph icon, the numeric value, and an optional
# sublabel. The chip itself is cached in _chips[key]; its value/sublabel
# Labels are exposed via meta so _update_chip can rewrite them without
# walking the tree.
func _build_hud_chips() -> void:
	if stats_bar == null:
		return
	var bar: HBoxContainer = stats_bar.get_node_or_null("HBox") as HBoxContainer
	if bar == null:
		return
	stats_bar.clip_contents = true
	bar.clip_contents = true
	# Clear any pre-existing children (re-entrant safety in case _ready runs twice).
	for c in bar.get_children():
		c.queue_free()
	_chips.clear()

	# Defs: ordered list of (key, icon, accent_color). Order = visual order
	# left-to-right in the bar.
	var defs: Array = [
		{"key": "mood",   "icon": UiIcons.chip_glyph("mood"), "color": Color8(170, 220, 170), "tier": "primary"},
		{"key": "water",  "icon": UiIcons.chip_glyph("water"), "color": Color8(127, 183, 216), "tier": "primary"},
		{"key": "alert",  "icon": UiIcons.chip_glyph("alert"), "color": Color8(224, 176, 96), "tier": "primary"},
		{"key": "state",  "icon": UiIcons.chip_glyph("state"), "color": Color8(154, 168, 200), "tier": "secondary"},
		{"key": "fish",   "icon": UiIcons.chip_glyph("fish"), "color": Color8(214, 176, 112), "tier": "secondary"},
		{"key": "flora",  "icon": UiIcons.chip_glyph("flora"), "color": Color8(134, 192, 132), "tier": "secondary"},
		{"key": "shrimp", "icon": UiIcons.chip_glyph("shrimp"), "color": Color8(214, 176, 112), "tier": "tertiary"},
		{"key": "snails", "icon": UiIcons.chip_glyph("snails"), "color": Color8(214, 176, 112), "tier": "tertiary"},
		{"key": "morphs", "icon": UiIcons.chip_glyph("morphs"), "color": Color8(224, 192, 96), "tier": "tertiary"},
	]
	for d in defs:
		var key: String = String(d["key"])
		var tier: String = String(d.get("tier", "secondary"))
		if key == "state":
			bar.add_child(PanelTheme.make_hud_chip_group_spacer())
			bar.add_child(PanelTheme.make_hud_chip_divider())
		elif tier == "secondary" and key == "fish":
			bar.add_child(PanelTheme.make_hud_chip_group_spacer())
			bar.add_child(PanelTheme.make_hud_chip_divider())
		var chip: Control = _make_chip(String(d["icon"]), d["color"] as Color, key, tier)
		bar.add_child(chip)
		_chips[key] = chip
		# Tapping a chip opens a sparkline popup showing the last ~2 minutes
		# of that metric's history. PanelContainer accepts gui_input out of
		# the box; we route the key + accent color along so the popup can
		# title + tint itself.
		var color: Color = d["color"] as Color
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		chip.gui_input.connect(func(ev): _on_chip_gui_input(ev, key, color))
	if not bool(_global_pref("chip_pulse_seen", false)):
		call_deferred("_pulse_stat_chips_once")


func _chip_tooltip(key: String) -> String:
	match key:
		"state":
			return "This is the tank's day and how fast time is moving.\nTap to see the cycle."
		"mood":
			return "This is how the tank feels right now.\nTap to open the story log."
		"water":
			return "This is the nitrogen cycle and the oxygen in the water.\nTap to open chemistry."
		"alert":
			return "Something in the tank needs care.\nTap for guidance."
		"fish":
			return "This is how many fish are in the tank.\nTap to see the recent count."
		"shrimp":
			return "This is how many shrimp are in the tank.\nTap to see the recent count."
		"snails":
			return "This is how many snails are in the tank.\nTap to see the recent count."
		"flora":
			return "This is how much of the tank the plants cover.\nTap to see the recent cover."
		"morphs":
			return "This is how many unique morphs are living here.\nTap to see the recent count."
	return "Tap for details."


# Wish #261 — shape glyph so chips stay distinct without hue alone.
func _chip_shape_glyph(key: String) -> String:
	match key:
		"mood": return "●"
		"water": return "◆"
		"alert": return "▲"
		"state": return "■"
		"fish": return "◉"
		"shrimp": return "◇"
		"snails": return "○"
		"flora": return "♣"
		"morphs": return "✦"
	return "•"


func _pulse_stat_chips_once() -> void:
	for chip in _chips.values():
		var tw := create_tween()
		tw.set_loops(2)
		tw.tween_property(chip, "modulate", Color(1.2, 1.2, 1.15, 1.0), 0.35)
		tw.tween_property(chip, "modulate", Color.WHITE, 0.35)
	_set_global_pref("chip_pulse_seen", true)


# Construct a single chip widget. Caches the value + sublabel Labels via meta
# so _update_chip can find them without walking the subtree on every tick.
func _make_chip(icon: String, accent: Color, key: String = "", tier: String = "secondary") -> Control:
	var pc := PanelContainer.new()
	var style := PanelTheme.flat_box()
	# Chips sit inside the StatsBar's tinted panel — no fill, just a 2-px
	# accent strip on the left so the eye can find each category.
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = _chip_idle_border()
	style.border_width_left = 3 if tier == "primary" else 2
	style.corner_radius_top_left = PanelTheme.CORNER_CHIP
	style.corner_radius_top_right = PanelTheme.CORNER_CHIP
	style.corner_radius_bottom_left = PanelTheme.CORNER_CHIP
	style.corner_radius_bottom_right = PanelTheme.CORNER_CHIP
	if PanelTheme.cohesion_active():
		style.border_color = _chip_idle_border().lerp(PanelTheme.cohesion_border(), 0.45)
	style.content_margin_left = PanelTheme.SPACE_2
	style.content_margin_right = PanelTheme.SPACE_2 + PanelTheme.SPACE_1
	style.content_margin_top = PanelTheme.SPACE_1
	style.content_margin_bottom = PanelTheme.SPACE_1
	pc.add_theme_stylebox_override("panel", style)
	pc.set_meta("chip_style", style)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(hb)

	var icon_wrap := CenterContainer.new()
	icon_wrap.custom_minimum_size = Vector2(18, 20)
	var icon_lbl := Label.new()
	icon_lbl.text = icon
	icon_lbl.add_theme_font_size_override("font_size", PanelTheme.SIZE_ITEM)
	icon_lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_wrap.add_child(icon_lbl)
	hb.add_child(icon_wrap)

	# Color-blind redundancy: a small shape glyph rides beside the icon.
	# VISUAL_TRUTH #431 — chip_ok / chip_warn / chip_alert textures swap in when
	# the metric goes hot (see _paint_chip_chrome); idle keeps the category mark.
	if not key.is_empty():
		var shape := Label.new()
		shape.name = "ShapeGlyph"
		shape.text = _chip_shape_glyph(key)
		PanelTheme.apply_font(shape, PanelTheme.FONT_MONO, PanelTheme.SIZE_CAPTION)
		shape.add_theme_color_override("font_color", PanelTheme.DIM_FG)
		shape.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(shape)
		pc.set_meta("shape_label", shape)
		var status := TextureRect.new()
		status.name = "StatusGlyph"
		status.custom_minimum_size = Vector2(12, 12)
		status.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		status.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		status.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		status.modulate = PanelTheme.DIM_FG
		status.visible = false
		hb.add_child(status)
		pc.set_meta("status_icon", status)
		pc.set_meta("chip_hot", 0) # 0 idle · 1 warn · 2 critical

	# Value → Mono so digits line up; size carries the tier hierarchy.
	var value_lbl := Label.new()
	value_lbl.add_theme_color_override("font_color", PanelTheme.VALUE_FG)
	value_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	PanelTheme.as_mono(value_lbl, PanelTheme.SIZE_BODY if tier == "primary" else PanelTheme.SIZE_SMALL)
	hb.add_child(value_lbl)

	# Sublabel floored at SIZE_CAPTION (11) — the project's legibility minimum.
	var sublabel_lbl := Label.new()
	sublabel_lbl.add_theme_font_size_override("font_size", PanelTheme.SIZE_CAPTION)
	sublabel_lbl.add_theme_color_override("font_color", PanelTheme.DIM_FG)
	sublabel_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(sublabel_lbl)

	pc.set_meta("value_label", value_lbl)
	pc.set_meta("sublabel_label", sublabel_lbl)
	pc.set_meta("icon_label", icon_lbl)
	pc.set_meta("accent", accent)
	pc.set_meta("tier", tier)
	pc.focus_mode = Control.FOCUS_ALL
	pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not key.is_empty():
		pc.tooltip_text = _chip_tooltip(key)
		pc.accessibility_name = _chip_tooltip(key)
	return pc


# Update a chip's value + sublabel. `warn` re-tints the chip red when a
# threshold is crossed (low O₂, paused, etc.); `visible_` hides the whole chip
# when the metric isn't relevant (e.g. no morphs yet).
func _update_chip(key: String, value: String, sublabel: String,
		visible_: bool, warn: bool, critical: bool = false) -> void:
	var chip: Control = _chips.get(key, null) as Control
	if chip == null:
		return
	chip.visible = visible_
	if not visible_:
		return
	var v: Label = chip.get_meta("value_label", null) as Label
	var s: Label = chip.get_meta("sublabel_label", null) as Label
	if v != null and v.text != value:
		v.text = value
	if s != null:
		var sub: String = _truncate_chip_sublabel(sublabel, key)
		if s.text != sub:
			s.text = sub
	# PLAYER_WISH #244 — red is dying; amber is urgent-but-not-dying.
	var warn_mod: Color = Color(1.0, 1.0, 1.0)
	var hot_tier: int = 0
	if critical:
		warn_mod = Color(1.0, 0.62, 0.62)
		hot_tier = 2
	elif warn:
		warn_mod = Color(1.0, 0.86, 0.62) if key == "alert" else Color(1.0, 0.7, 0.7)
		hot_tier = 1
	if chip.modulate != warn_mod:
		chip.modulate = warn_mod
	chip.set_meta("chip_hot", hot_tier)
	_paint_chip_chrome(chip, warn or critical)


func _chip_idle_border() -> Color:
	return Color(PanelTheme.BORDER.r, PanelTheme.BORDER.g, PanelTheme.BORDER.b, 0.45)


func _paint_chip_chrome(chip: Control, hot: bool) -> void:
	var accent: Color = chip.get_meta("accent", PanelTheme.VALUE_FG)
	var ink := accent if hot else PanelTheme.DIM_FG
	var edge := accent if hot else _chip_idle_border()
	var style := chip.get_meta("chip_style", null) as StyleBoxFlat
	if style != null:
		style.border_color = edge
	var icon: Label = chip.get_meta("icon_label", null) as Label
	if icon != null:
		icon.add_theme_color_override("font_color", ink)
	var shape: Label = chip.get_meta("shape_label", null) as Label
	var status: TextureRect = chip.get_meta("status_icon", null) as TextureRect
	var hot_tier: int = int(chip.get_meta("chip_hot", 0))
	if status != null and _UiNavIcons.has("chip_ok"):
		var status_id := "chip_ok"
		if hot_tier >= 2:
			status_id = "chip_alert"
		elif hot_tier >= 1:
			status_id = "chip_warn"
		# Hot chips show the #431 bitmap; idle keeps the Unicode category mark.
		var show_status: bool = hot_tier > 0
		status.visible = show_status
		if show_status:
			status.texture = _UiNavIcons.texture(status_id)
			status.modulate = ink
		if shape != null:
			shape.visible = not show_status
	if shape != null and shape.visible:
		shape.add_theme_color_override("font_color", ink)


func _stats_bar_inner_width() -> float:
	if stats_bar == null:
		return 0.0
	var vp_w: float = get_viewport().get_visible_rect().size.x
	var right_edge: float = vp_w + stats_bar.offset_right
	return maxf(0.0, right_edge - stats_bar.offset_left - 12.0)


func _chip_row_min_width() -> float:
	if stats_bar == null:
		return 0.0
	var bar: HBoxContainer = stats_bar.get_node_or_null("HBox") as HBoxContainer
	if bar == null:
		return 0.0
	return bar.get_combined_minimum_size().x


func _day_clock_gap() -> Control:
	var bar: HBoxContainer = stats_bar.get_node_or_null("HBox") as HBoxContainer
	if bar == null:
		return null
	var gap: Control = bar.get_node_or_null("DayClockGap") as Control
	if gap == null:
		gap = Control.new()
		gap.name = "DayClockGap"
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(gap)
	return gap


func _fit_stat_chips() -> void:
	if stats_bar == null or _chips.is_empty():
		return
	var avail: float = _stats_bar_inner_width()
	if avail < 8.0:
		return
	# The day strip keeps a slot on the right. Chips fit in what remains,
	# so a full set of counts cannot push the cycle off the header.
	var hide_clock: bool = _photo_framing or _immersive_mode
	var clock_w: float = 0.0
	if not hide_clock:
		if avail >= 760.0:
			clock_w = 320.0
		elif avail >= 560.0:
			clock_w = 240.0
	var gap: Control = _day_clock_gap()
	if gap != null:
		gap.custom_minimum_size.x = clock_w
	var compact_hide: Array[String] = ["shrimp", "snails", "morphs"]
	var show_subs: bool = _hud_layout == "wide" and not _aquascape.is_active
	for key in _chips.keys():
		var chip: Control = _chips[key] as Control
		if chip == null:
			continue
		if _hud_layout == "compact" and key in compact_hide:
			chip.visible = false
		var sub: Label = chip.get_meta("sublabel_label", null) as Label
		if sub != null:
			sub.visible = show_subs and chip.visible
	if _chip_row_min_width() > avail:
		for key in _chips.keys():
			var chip: Control = _chips[key] as Control
			if chip == null:
				continue
			var sub: Label = chip.get_meta("sublabel_label", null) as Label
			if sub != null:
				sub.visible = false
	for key in ["morphs", "snails", "shrimp", "flora"]:
		if _chip_row_min_width() <= avail:
			break
		var chip: Control = _chips.get(key, null) as Control
		if chip != null and chip.visible:
			chip.visible = false
	_place_day_clock(clock_w)


func _place_day_clock(clock_w: float) -> void:
	_ensure_day_clock()
	if _day_clock == null or not is_instance_valid(_day_clock) or stats_bar == null:
		return
	if clock_w < 220.0:
		_day_clock.visible = false
		return
	var vp_w: float = get_viewport().get_visible_rect().size.x
	var right_edge: float = vp_w + stats_bar.offset_right - 6.0
	_day_clock.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_day_clock.visible = true
	_day_clock.offset_left = right_edge - clock_w
	_day_clock.offset_right = right_edge
	_day_clock.offset_top = stats_bar.offset_top + 5.0
	_day_clock.offset_bottom = _day_clock.offset_top + 36.0


func _truncate_chip_sublabel(text: String, key: String) -> String:
	if text.is_empty():
		return text
	var max_len: int = 28
	if _hud_layout == "wide":
		max_len = 22 if key in ["flora", "fish", "mood"] else 32
	elif _hud_layout == "medium":
		max_len = 18
	else:
		max_len = 14
	if text.length() <= max_len:
		return text
	return text.substr(0, max(0, max_len - 1)) + "…"


# Responsive layout. Three breakpoints driven by viewport width + touch:
#   wide   (≥1100):     all chips visible WITH sublabels
#   medium (700-1099):  all chips visible, sublabels hidden to save space
#   compact (<700, or touch+<900): minimal chips, tighter stats bar margins
# Called once at _ready and on every viewport size_changed.
func _on_viewport_resized() -> void:
	_apply_mobile_render_orientation_if_needed()
	_apply_hud_layout()
	_apply_rail_dock_layout()
	_apply_footer_layout()
	_apply_panel_layout()
	_apply_render_config()


# Rolling buffer of recent frame times. The Render panel reads this to
# draw its mini-sparkline; the adaptive-quality controller reads it to
# decide when to step the resolution up or down.
const _FRAME_HISTORY_LEN: int = 120
var _frame_history: PackedFloat32Array = PackedFloat32Array()
var _frame_history_head: int = 0
var _adaptive_t: float = 0.0
var _ambient_breath_t: float = 0.0
const _ADAPTIVE_TICK_S: float = 1.2


func _record_frame_time(dt: float) -> void:
	if _frame_history.size() < _FRAME_HISTORY_LEN:
		_frame_history.resize(_FRAME_HISTORY_LEN)
	_frame_history[_frame_history_head] = dt
	_frame_history_head = (_frame_history_head + 1) % _FRAME_HISTORY_LEN


func _frame_history_avg_fps() -> float:
	# Return rolling average FPS across the buffer. Discards zeros so a
	# half-filled buffer doesn't pull the average down.
	var sum: float = 0.0
	var n: int = 0
	for v in _frame_history:
		if v > 0.0001:
			sum += v
			n += 1
	if n == 0:
		return 60.0
	return float(n) / sum


# Pull the most recent N frame samples into a flat array ordered oldest
# → newest. Used by RenderPanel to draw the sparkline left-to-right.
func get_frame_history_ordered() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_FRAME_HISTORY_LEN)
	for i in _FRAME_HISTORY_LEN:
		out[i] = _frame_history[(_frame_history_head + i) % _FRAME_HISTORY_LEN]
	return out


# Step the SubViewport resolution + MSAA down when sustained FPS sits
# below target, and back up when there's headroom. Only runs when
# TankConfig.adaptive_quality is on. Stepping is conservative — one
# resolution tier per check, with a long hold between steps so we don't
# thrash near the threshold.
# Adaptive fidelity tiers — must stay aligned with RenderResolutionAudit.supported_tiers().
const _ADAPTIVE_RES_TIERS: Array = [
	{"w": 256, "h": 144},
	{"w": 384, "h": 216},
	{"w": 512, "h": 288},
	{"w": 768, "h": 432},
	{"w": 1024, "h": 576},
]
# After resolution hits the floor, step shader cost down instead of thrashing.
var _adaptive_shader_cost: int = 0


# Pixel look: a fish that is farther from the camera gets a slightly stronger
# creature outline so the silhouette survives the quantize pass.
func _creature_outline_amount(base: float) -> float:
	var amount: float = base
	var look: String = "pixel"
	var cfg_now: Node = _cfg()
	if cfg_now != null:
		look = str(cfg_now.get("render_look"))
	if look == "" or look == "pixel":
		if camera != null and cfg_now != null:
			var focus := Vector3(float(cfg_now.get("camera_target_x")), 2.0,
				float(cfg_now.get("camera_target_z")))
			var dist: float = camera.global_position.distance_to(focus)
			amount += clampf((dist - 18.0) / 32.0, 0.0, 1.0) * 0.07
			var view_h: float = 288.0
			if sub_viewport != null:
				view_h = maxf(64.0, float(sub_viewport.size.y))
			var body_px: float = MotionLod.amplitude_px(0.5, MotionLod.px_per_unit(camera, focus, view_h))
			amount += MotionLod.distant_outline_boost(body_px)
	if OS.get_name() == "macOS":
		amount = minf(amount, 0.36)
	return amount


# Drop cost in this order: the finish pass, the pigment field, a lite look,
# then the pixel potato uniforms.
const ADAPTIVE_LADDER: Array[String] = [
	"finish_pass", "pigment_field", "lite_look", "pixel_potato",
]


func adaptive_ladder_name(cost: int) -> String:
	if cost <= 0 or cost > ADAPTIVE_LADDER.size():
		return "full"
	return ADAPTIVE_LADDER[cost - 1]


func _apply_adaptive_shader_cost() -> void:
	var sm := _quantize_material()
	var cfg := _cfg()
	if sm == null or cfg == null:
		return
	sm.set_shader_parameter("outline_strength",
		float(cfg.outline_strength) * VoxelMat.tier_post_outline_scale())
	sm.set_shader_parameter("creature_outline_strength",
		_creature_outline_amount(float(cfg.creature_outline_strength)) * VoxelMat.tier_post_outline_scale())
	sm.set_shader_parameter("crt_strength", float(cfg.crt_strength))
	sm.set_shader_parameter("region_aware_dither",
		(1.0 if cfg.dither_region_aware else 0.0) * VoxelMat.tier_post_region_dither())
	sm.set_shader_parameter("palette_bank_lock",
		1.0 if cfg.palette_bank_lock else 0.0)
	sm.set_shader_parameter("bloom_strength", float(cfg.get("pp_bloom_strength")))
	sm.set_shader_parameter("dither_strength", float(cfg.dither_strength))
	if _adaptive_shader_cost >= 1:
		sm.set_shader_parameter("outline_strength", 0.0)
		sm.set_shader_parameter("crt_strength", 0.0)
		sm.set_shader_parameter("bloom_strength", 0.0)
	# PigmentField is a plain Node (no CanvasItem.visible). Tier 2 is the
	# existing "buffer off / do not step" path — use that to drop the field.
	if _pigment_field != null and is_instance_valid(_pigment_field):
		if _adaptive_shader_cost >= 2:
			_pigment_field.call("apply_tier", 2)
		else:
			var restore_tier := 0
			if cfg != null:
				restore_tier = int(cfg.get("shader_perf_tier"))
				if bool(cfg.get("battery_saver")):
					restore_tier = 2
			_pigment_field.call("apply_tier", restore_tier)
	if _adaptive_shader_cost >= 3:
		sm.set_shader_parameter("region_aware_dither", 0.0)
		sm.set_shader_parameter("palette_bank_lock", 0.0)
		var look_now := _RenderLook.resolve_id(String(cfg.get("render_look")))
		_bind_look_pass(look_now, 2)
	elif _adaptive_shader_cost < 3:
		var look_full := _RenderLook.resolve_id(String(cfg.get("render_look")))
		_bind_look_pass(look_full, 0)
	if _adaptive_shader_cost >= 4:
		sm.set_shader_parameter("dither_strength", 0.4)
	# The water volume and its projected caustics are the other large
	# full-screen shader cost. Keep tier 0 cinematic; only simplify their
	# high-frequency Worley layers after the existing post-process fallback has
	# stepped down. World caches the value, so this has no steady-state churn.
	if world != null and world.has_method("set_aquatic_shader_detail"):
		world.set_aquatic_shader_detail(_adaptive_shader_cost)
	if _sim != null:
		if _adaptive_shader_cost >= 3:
			_sim.pearling_budget_scale = 0.0
		elif _adaptive_shader_cost >= 2:
			_sim.pearling_budget_scale = 0.45
		else:
			_sim.pearling_budget_scale = 1.0


func _adaptive_quality_tick(dt: float) -> void:
	var cfg := _cfg()
	if cfg == null or not bool(cfg.get("adaptive_quality")):
		return
	# REFINEMENT_II #74 — step shader cost immediately on governor breach.
	if PerfGovernor.governor_step_down() and _adaptive_shader_cost < 4:
		_adaptive_shader_cost += 1
		_apply_adaptive_shader_cost()
		_frame_history.fill(0.0)
		return
	_adaptive_t += dt
	if _adaptive_t < _ADAPTIVE_TICK_S:
		return
	_adaptive_t = 0.0
	# Need a half-full buffer before we trust the average.
	var filled: int = 0
	for v in _frame_history:
		if v > 0.0001:
			filled += 1
	if filled < _FRAME_HISTORY_LEN / 2.0:
		return
	var fps: float = _frame_history_avg_fps()
	var target_fps: float = float(cfg.get("adaptive_quality_target_fps"))
	# Never chase a target the frame cap forbids. Mobile defaults to
	# fps_cap = 30 while the quality target ships at 55, so without this the
	# scaler read every capped-but-healthy device as 25 fps short and walked
	# the render resolution all the way down to 256x144 on first launch.
	# Aim just under the cap so a device that is genuinely holding the cap
	# reads as having headroom.
	if Engine.max_fps > 0:
		target_fps = minf(target_fps, float(Engine.max_fps) * 0.97)
	# #63 — fold governor p95 pressure into the FPS the scaler sees.
	fps -= PerfGovernor.adaptive_fps_penalty()
	var governor_down: bool = PerfGovernor.governor_step_down()
	var governor_block_up: bool = PerfGovernor.governor_step_up_block()
	# Find current tier index.
	var cur_w: int = int(cfg.get("render_width"))
	var cur_h: int = int(cfg.get("render_height"))
	var cur_idx: int = -1
	for i in _ADAPTIVE_RES_TIERS.size():
		var t: Dictionary = _ADAPTIVE_RES_TIERS[i]
		if int(t["w"]) == cur_w and int(t["h"]) == cur_h:
			cur_idx = i
			break
	if cur_idx < 0:
		return  # custom resolution; don't auto-adjust
	# Step down if we're missing target by >10%, or the governor is hot.
	if fps < target_fps * 0.90 or (governor_down and fps < target_fps * 1.08):
		if cur_idx > 0:
			var stepped := false
			for step_i in range(cur_idx - 1, -1, -1):
				var nt: Dictionary = _ADAPTIVE_RES_TIERS[step_i]
				var even := _even_adaptive_size(int(nt["w"]), int(nt["h"]))
				if even.x >= cur_w and even.y >= cur_h:
					continue
				cfg.set("render_width", even.x)
				cfg.set("render_height", even.y)
				_apply_render_config()
				_frame_history.fill(0.0)
				stepped = true
				break
			if stepped:
				return
		if _adaptive_shader_cost < 4:
			_adaptive_shader_cost += 1
			_apply_adaptive_shader_cost()
			_frame_history.fill(0.0)
			return
	# Step up if we have >25% headroom and could increase quality.
	if fps > target_fps * 1.25 and not governor_block_up:
		if _adaptive_shader_cost > 0:
			_adaptive_shader_cost -= 1
			_apply_adaptive_shader_cost()
			_frame_history.fill(0.0)
			return
		if cur_idx < _ADAPTIVE_RES_TIERS.size() - 1:
			var nt2: Dictionary = _ADAPTIVE_RES_TIERS[cur_idx + 1]
			cfg.set("render_width", int(nt2["w"]))
			cfg.set("render_height", int(nt2["h"]))
			_apply_render_config()
			_frame_history.fill(0.0)


func _even_adaptive_size(want_w: int, want_h: int) -> Vector2i:
	var win := get_viewport().get_visible_rect().size
	return RenderResolutionAudit.even_divisor_size(want_w, want_h, int(win.x), int(win.y))


# Update the palette_quantize shader's `palette_tint` uniform based on
# the current SimDriver day_phase. Picks one of four anchor tints and
# blends smoothly between them so the visual transition is continuous,
# not stepwise. Anchors:
#   day_phase 0.00 (dawn)    → warm rose
#   day_phase 0.25 (midday)  → neutral 1,1,1
#   day_phase 0.50 (dusk)    → amber
#   day_phase 0.75 (midnight)→ dark cool blue (actually dark this time)
#
# Anchors below set the BASE tint per phase. The Light panel's intensity /
# warmth / master controls then multiply on top so the user gets visible
# feedback when they touch the sliders. _TOD_NIGHT used to be (0.78, 0.86,
# 1.04) which just shifted hue without darkening — night looked like day.
const _TOD_DAWN: Vector3 = Vector3(1.02, 0.88, 0.82)
const _TOD_DAY: Vector3 = Vector3(1.00, 1.00, 1.00)
const _TOD_DUSK: Vector3 = Vector3(1.04, 0.82, 0.70)
const _TOD_NIGHT: Vector3 = Vector3(0.38, 0.42, 0.52)
# VISUAL_TRUTH #080 — beam colour temperature anchors (main ↔ iaq_beam_temp_mul).
const _TOD_BEAM_KELVIN_DAWN: float = 2700.0
const _TOD_BEAM_KELVIN_DAY: float = 6500.0
const _TOD_BEAM_KELVIN_DUSK: float = 2700.0
const _TOD_BEAM_KELVIN_NIGHT: float = 2700.0
var _palette_tint_smooth: Vector3 = Vector3(1.0, 1.0, 1.0)
var _palette_night_blend_smooth: float = 0.0
var _lamp_on_known: bool = false
var _lamp_was_on: bool = true
var _lamp_settle: float = 0.0
var _last_written_palette_tint: Vector3 = Vector3(-999.0, -999.0, -999.0)
var _last_room_light: float = -1.0
var _last_beam_temp_mul: Vector3 = Vector3(-1.0, -1.0, -1.0)
var _last_key_floor: float = -1.0
var _glance_cam_pos: Vector3 = Vector3(INF, INF, INF)
var _glance_cam_rot_hash: float = 0.0
var _shadow_cam_pos: Vector3 = Vector3(INF, INF, INF)
const _PALETTE_TINT_EPS: float = 1.0 / 512.0


func _write_palette_tint_if_changed(mat: ShaderMaterial, tint: Vector3) -> void:
	if not _mat_has_uniform(mat, "palette_tint"):
		return
	if tint.distance_squared_to(_last_written_palette_tint) >= _PALETTE_TINT_EPS * _PALETTE_TINT_EPS:
		ShaderUniformLedger.write(mat, "palette_tint", tint)
		_last_written_palette_tint = tint


func _pause_desaturate_tint(t: Vector3) -> Vector3:
	# VISUAL_TRUTH_500 #399 — paused sim reads calmer than live play.
	if _photo_framing or not TimeAuthority.is_paused():
		return t
	var lum: float = t.dot(Vector3(0.299, 0.587, 0.114))
	return t.lerp(Vector3(lum, lum, lum), 0.12)


func _update_palette_tod_tint() -> void:
	var mat := _quantize_material()
	if mat == null:
		return
	_advance_look_time()
	_set_post_uniform(mat, &"look_time", _look_time)
	_tick_pigment()
	var phase: float = 0.25  # default to midday if no sim yet
	if _sim != null and _sim.get("day_phase") != null:
		phase = fposmod(float(_sim.day_phase), 1.0)
	# Pick the four anchor tints — built-in unless the user has overridden
	# them in the per-phase color section of the Light panel.
	var cfg_pre := _cfg()
	var dawn_v: Vector3 = _TOD_DAWN
	var day_v: Vector3 = _TOD_DAY
	var dusk_v: Vector3 = _TOD_DUSK
	var night_v: Vector3 = _TOD_NIGHT
	if cfg_pre != null and bool(cfg_pre.tod_use_overrides):
		dawn_v = Vector3(cfg_pre.tod_dawn_color.r, cfg_pre.tod_dawn_color.g, cfg_pre.tod_dawn_color.b)
		day_v = Vector3(cfg_pre.tod_day_color.r, cfg_pre.tod_day_color.g, cfg_pre.tod_day_color.b)
		dusk_v = Vector3(cfg_pre.tod_dusk_color.r, cfg_pre.tod_dusk_color.g, cfg_pre.tod_dusk_color.b)
		night_v = Vector3(cfg_pre.tod_night_color.r, cfg_pre.tod_night_color.g, cfg_pre.tod_night_color.b)
	# Four-segment lerp on the unit circle: 0→0.25 dawn→day, 0.25→0.5 day→dusk,
	# 0.5→0.75 dusk→night, 0.75→1 night→dawn.
	var t: Vector3
	if phase < 0.25:
		t = dawn_v.lerp(day_v, phase / 0.25)
	elif phase < 0.5:
		t = day_v.lerp(dusk_v, (phase - 0.25) / 0.25)
	elif phase < 0.75:
		t = dusk_v.lerp(night_v, (phase - 0.5) / 0.25)
	else:
		t = night_v.lerp(dawn_v, (phase - 0.75) / 0.25)
	var beam_k: float = _tod_beam_kelvin(phase)
	var beam_k_mul: Vector3 = _kelvin_rgb_normalized(beam_k)
	t *= beam_k_mul
	if beam_k_mul.distance_squared_to(_last_beam_temp_mul) > 0.000004:
		_last_beam_temp_mul = beam_k_mul
		RenderingServer.global_shader_parameter_set("iaq_beam_temp_mul", beam_k_mul)
	var key_fl: float = _scenario_key_floor()
	if absf(key_fl - _last_key_floor) > 0.001:
		_last_key_floor = key_fl
		RenderingServer.global_shader_parameter_set("iaq_key_floor", key_fl)
	VoxelMat.update_substrate_sun_shadow(_tod_sun_shadow_offset(phase))
	# Apply user controls so the sliders are NOT cosmetic. Order matters:
	#   1. Intensity scales overall brightness (cfg.light_energy 0..1).
	#   2. Warmth nudges hue between cool and warm (cfg.light_warmth 0..1).
	#   3. Master kill switch overrides everything → near-black.
	# Defaults preserve the legacy feel when sliders sit at their mid-points.
	var cfg := _cfg()
	if cfg != null:
		# Global intensity is a 2-segment curve anchored at 0.5 → 1.0 so saved
		# tanks keep their look. Below 0.5 the scene dims down toward 0.15;
		# above 0.5 it lifts to 1.4 for an over-bright "noon" feel.
		# A lit tank is spared the room's dimness; the room geometry takes it
		# instead through iaq_room_light (LightingRig.global_brightness).
		var global_b: float = LightingRig.global_brightness(float(cfg.global_intensity))
		var tank_lit: bool = bool(cfg.tank_lights_on) and bool(cfg.light_master_enabled)
		var bright: float = LightingRig.frame_brightness(global_b,
			LightingRig.lamp_hold(tank_lit, LightingRig.fixture_output(cfg,
				SimGate.daylight(_sim, 1.0))))
		var room_l: float = LightingRig.room_light(global_b, bright)
		if absf(room_l - _last_room_light) > 0.002:
			_last_room_light = room_l
			RenderingServer.global_shader_parameter_set("iaq_room_light", room_l)
		t *= bright
		# Warmth tint: 0.0 cools (boost blue, drop red), 1.0 warms (boost red,
		# drop blue). 0.5 is neutral. Effect is multiplicative on top of the
		# phase tint so dusk + max warmth reads as a deep amber.
		var warmth: float = clampf(float(cfg.global_warmth), 0.0, 1.0)
		var warm_mod: Vector3 = Vector3(
			lerpf(0.90, 1.06, warmth),  # red
			lerpf(0.96, 1.00, warmth),  # green
			lerpf(1.06, 0.86, warmth))  # blue (inverse)
		t *= warm_mod
		# Master off: the tank effectively goes black. Tiny ambient floor so
		# silhouettes are still readable enough to find the rail buttons.
		if not bool(cfg.light_master_enabled):
			t = Vector3(0.04, 0.04, 0.07)
		# Loom #368: SimDriver has no `calm`; derive tank calm from TankMind
		# valence (up) and arousal (down). Fallback 0.75 matches the old default.
		var calm: float = 0.75
		if _sim != null:
			var tm_v: Variant = _sim.get("_tank_mind")
			if tm_v is Dictionary:
				var tm: Dictionary = tm_v as Dictionary
				var val: float = float(tm.get("mood_valence", 0.0))
				var ar: float = float(tm.get("mood_arousal", 0.2))
				calm = clampf(0.55 + val * 0.35 - ar * 0.45, 0.15, 1.0)
		var breath: float = 1.0 + AestheticsRuntime.ambient_breath(_ambient_breath_t, calm)
		var target_t: Vector3 = _pause_desaturate_tint(t * breath)
		_step_palette_tint(target_t)
		_write_palette_tint_if_changed(mat, _palette_tint_smooth)
	else:
		var breath_e: float = 1.0 + AestheticsRuntime.ambient_breath(_ambient_breath_t, 0.75)
		var target_e: Vector3 = _pause_desaturate_tint(t * breath_e)
		_step_palette_tint(target_e)
		_write_palette_tint_if_changed(mat, _palette_tint_smooth)
	# Drive the day/night palette blend off the same daylight curve the
	# sim uses for photosynthesis. Smoothstep on top of the cosine bell so
	# the transition has a defined "dusk" knee instead of feeling washy.
	var dl: float = SimGate.daylight(_sim, 1.0)
	var night_blend: float = smoothstep(0.05, 0.55, 1.0 - dl)
	if _sim != null:
		var sunset_hour: float = clampf(
			1.0 - absf(fposmod(float(_sim.day_phase), 1.0) - 0.5) / 0.12, 0.0, 1.0)
		night_blend *= 1.0 - sunset_hour * 0.28
		var deep_night: float = 1.0 - smoothstep(0.08, 0.38, dl)
		var tank_on: bool = cfg == null or LightingRig.fixture_output(cfg, dl) > 0.001
		if tank_on and deep_night > 0.35:
			night_blend *= lerpf(1.0, 0.38, smoothstep(0.35, 1.0, deep_night))
			var bloom_boost: float = 0.85 + deep_night * 0.14
			if _sim != null and _sim.has_method("spark_dawn_active") and _sim.spark_dawn_active():
				bloom_boost = 1.05 + deep_night * 0.25
			var a11y: float = _sim.night_a11y_pulse() if _sim != null and _sim.has_method("night_a11y_pulse") else 0.0
			if a11y > 0.0:
				bloom_boost *= 1.0 + a11y * 0.08
			_set_post_uniform(mat, &"bloom_strength", bloom_boost)
			_set_post_uniform(mat, &"bloom_threshold", 0.68 - deep_night * 0.14)
		else:
			_set_post_uniform(mat, &"bloom_strength", 0.85)
			_set_post_uniform(mat, &"bloom_threshold", 0.68)
	night_blend = smoothstep(0.0, 1.0, night_blend)
	_palette_night_blend_smooth = lerpf(
		_palette_night_blend_smooth, night_blend,
		minf(1.0, get_process_delta_time() * 0.35))
	if _palette_cross_left > 0.0 and _palette_cross_old != null:
		_palette_cross_left = maxf(0.0, _palette_cross_left - get_process_delta_time())
		_set_post_uniform(mat, &"palette_tex_night", _palette_cross_old)
		_set_post_uniform(mat, &"palette_night_blend", clampf(_palette_cross_left / 0.5, 0.0, 1.0))
		if _palette_cross_left <= 0.0 and _palette_night_tex != null:
			_set_post_uniform(mat, &"palette_tex_night", _palette_night_tex)
	else:
		_set_post_uniform(mat, &"palette_night_blend", _palette_night_blend_smooth * (1.0 if cfg == null else clampf(float(cfg.get("night_palette_scale")), 0.0, 1.5)))
	_set_post_uniform(mat, &"day_phase", phase)
	var sunset_w := 0.0
	if _sim != null:
		sunset_w = clampf(1.0 - absf(fposmod(float(_sim.day_phase), 1.0) - 0.5) / 0.12, 0.0, 1.0)
	_set_post_uniform(mat, &"sunset_warmth", sunset_w)
	var moon := 0.0
	if cfg != null and bool(cfg.get("moonlight_enabled")):
		moon = float(cfg.get("moonlight_intensity")) * _palette_night_blend_smooth
	_set_post_uniform(mat, &"moonlight", moon)
	_set_post_uniform(mat, &"photo_marks", 1.0 if _photo_framing else 0.0)
	var lights_on := cfg == null or bool(cfg.get("tank_lights_on"))
	if _lamp_on_known and _lamp_was_on and not lights_on:
		_lamp_settle = 1.0
	_lamp_was_on = lights_on
	_lamp_on_known = true
	if _lamp_settle > 0.0:
		_lamp_settle = maxf(0.0, _lamp_settle - get_process_delta_time() / 2.0)
	_set_post_uniform(mat, &"lamp_settle", _lamp_settle)
	# Push user-controlled post-process uniforms every tick. Cheap (constant
	# count of small uniforms) and lets the sliders react live.
	if cfg != null:
		var vig: float = float(cfg.pp_vignette_strength)
		if _photo_framing and camera != null:
			vig = _PhotoLens.vignette_for_fov(vig, camera.fov)
		if dl < 0.28:
			vig = maxf(vig, 0.32 + (1.0 - dl) * 0.22)
		if _sim != null and _sim.has_method("spark_dawn_active") and _sim.spark_dawn_active():
			vig *= 0.82
		_set_post_uniform(mat, &"vignette_strength", vig)
		_set_post_uniform(mat, &"vignette_falloff", float(cfg.pp_vignette_falloff))
		# Bloom + outline + dither + CRT only override the defaults when the
		# user has actually moved them off the legacy values (we still set
		# every frame for simplicity — the shader handles 0 gracefully).
		_set_post_uniform(mat, &"outline_strength", float(cfg.outline_strength))
		_set_post_uniform(mat, &"creature_outline_strength",
			_creature_outline_amount(float(cfg.creature_outline_strength)))
		# Dusk/night: ease dither so dark palette entries keep midtones instead
		# of crushing to black stipple.
		var dither_live: float = float(cfg.dither_strength)
		if dl < 0.45:
			var dusk_ease: float = smoothstep(0.45, 0.08, dl)
			dither_live *= lerpf(1.0, 0.62, dusk_ease)
		_set_post_uniform(mat, &"dither_strength", dither_live)
		_set_post_uniform(mat, &"room_dither_scale", float(cfg.get("room_dither_scale")))
		_set_post_uniform(mat, &"crt_strength", float(cfg.crt_strength))
		_set_post_uniform(mat, &"fxaa_strength", float(cfg.get("display_fxaa")))
		_set_post_uniform(mat, &"deband_strength", float(cfg.get("display_deband")))
		_set_post_uniform(mat, &"region_aware_dither",
			1.0 if cfg.dither_region_aware else 0.0)
		_set_post_uniform(mat, &"palette_bank_lock",
			1.0 if cfg.palette_bank_lock else 0.0)
		_set_post_uniform(mat, &"dither_world_lock",
			1.0 if cfg.dither_world_lock else 0.0)
		_set_post_uniform(mat, &"dither_world_origin",
			Vector2(float(cfg.camera_target_x), float(cfg.camera_target_z)))
		# Bloom is now a real user control — always push the slider value so
		# the panel feels responsive. The dynamic night-bloom boost is
		# preserved by the per-section logic above, which writes BEFORE this
		# line — so we override it with the user's pick if they touched it.
		_set_post_uniform(mat, &"bloom_strength", float(cfg.pp_bloom_strength))
		var bloom_spread: float = 1.0
		if world != null and world.get("_cached_water_column") is Dictionary:
			var column: Dictionary = world._cached_water_column
			bloom_spread = lerpf(1.0, 1.65, clampf(1.0 - float(column.get("transmittance", 1.0)), 0.0, 1.0))
		_set_post_uniform(mat, &"bloom_spread", bloom_spread)
		_set_post_uniform(mat, &"bloom_threshold", float(cfg.pp_bloom_threshold))
		_set_post_uniform(mat, &"film_grain_strength", float(cfg.film_grain_strength))
		_set_post_uniform(mat, &"selective_glow", float(cfg.selective_glow_strength))
		_set_post_uniform(mat, &"crt_mode", float(cfg.crt_mode))
		_set_post_uniform(mat, &"outline_subject_bias", float(cfg.get("outline_subject_bias")))
		_set_post_uniform(mat, &"dither_substrate_coarse", float(cfg.get("dither_substrate_coarse")))
		_set_post_uniform(mat, &"quantize_vibrance", float(cfg.get("quantize_vibrance")))
		_set_post_uniform(mat, &"quantize_chroma_weight", float(cfg.get("quantize_chroma_weight")))
		_set_post_uniform(mat, &"bank_soft_penalty", float(cfg.get("bank_soft_penalty")))
		_set_post_uniform(mat, &"tint_water_keep", float(cfg.get("tint_water_keep")))
		var trans: float = 1.0
		if world != null:
			var wc: Variant = world.get("_cached_water_column")
			if wc is Dictionary and not (wc as Dictionary).is_empty():
				trans = float((wc as Dictionary).get("transmittance", 1.0))
		var tank_hg: float = _tank_health_grade(trans)
		VoxelMat.update_fauna_health_grade(tank_hg)
		_set_post_uniform(mat, &"health_grade", tank_hg)
		if bool(cfg.pixel_purity):
			_set_post_uniform(mat, &"dither_strength", maxf(float(cfg.dither_strength), 0.94))
			_set_post_uniform(mat, &"palette_bank_lock", 1.0)
			_set_post_uniform(mat, &"film_grain_strength",
				maxf(float(cfg.film_grain_strength), 0.08))


# The tank's health as one 0..1 number for the grade shader
# (VISUAL_DIRECTIONS #14). Clarity alone could not tell a thriving tank from
# one whose stock had been wiped out in perfectly clear water.
#
# Every signal is optional: a missing sim, or a sim that predates one of these
# accessors, contributes 1.0 (healthy) rather than dragging the grade down —
# a tank must never LOOK sick because a getter was renamed.
func _tank_health_grade(transmittance: float) -> float:
	var clarity: float = AestheticsRuntime.health_grade_from_transmittance(transmittance)
	var fauna: float = 1.0
	var algae_ok: float = 1.0
	var plants: float = 1.0
	if _sim != null:
		# Fauna: live stock against the tank's own carrying capacity, so a
		# lightly-stocked nano is not permanently "sick".
		var live: int = _sim.fish.size() + _sim.shrimp.size()
		var want: float = 6.0
		if world != null and world.has_method("pop_cap"):
			want = maxf(float(world.pop_cap( "fish", 6)), 1.0)
		fauna = clampf(float(live) / maxf(want * 0.45, 1.0), 0.0, 1.0)
		if _sim.has_method("fauna_completely_extinct") and _sim.fauna_completely_extinct():
			fauna = 0.0
		# Algae: crowding against the tank's own capacity.
		if world != null and world.has_method("algae_carrying_capacity"):
			var cap: float = maxf(float(world.call("algae_carrying_capacity")), 1.0)
			algae_ok = 1.0 - clampf(float(_sim.algae.size()) / cap, 0.0, 1.0)
		# Plants: the sim's own stability read is the best single proxy we
		# have for "the planted side of this tank is working".
		var stab: Variant = _sim.get("stability")
		if stab != null:
			plants = clampf(float(stab), 0.0, 1.0)
	return AestheticsRuntime.health_grade_from_state(clarity, fauna, algae_ok, plants)


# The tank picture covers the window on both axes. A kept frame used to
# leave black bars on the left and right.
func _hold_pixel_post_frame() -> void:
	if not is_instance_valid(_post_viewport):
		return
	var cfg := _cfg()
	var fps: float = 0.0
	var look: String = "pixel"
	if cfg != null:
		fps = float(cfg.get("pixel_anim_fps"))
		look = String(cfg.get("render_look"))
	if fps < 12.0 or look != "pixel":
		_pixel_hold = 0.0
		return
	_pixel_hold += get_process_delta_time()
	if _pixel_hold < 1.0 / fps:
		_post_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_pixel_hold = 0.0
		_post_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _display_glass_active(cfg: Node) -> bool:
	if cfg == null:
		return false
	var mode: float = float(cfg.get("crt_mode"))
	var curve: float = float(cfg.get("crt_curve"))
	var bloom: float = float(cfg.get("phosphor_bloom"))
	var bezel_amt: float = float(cfg.get("display_bezel"))
	var kind: float = float(cfg.get("display_mode"))
	return mode >= 3.0 or curve > 0.001 or bloom > 0.001 \
		or bezel_amt > 0.001 or kind > 0.5


func _sharp_upscale_active(cfg: Node, look_id: String) -> bool:
	if cfg == null or look_id != "pixel":
		return false
	if String(cfg.get("upscale_mode")) != "sharp":
		return false
	if not is_instance_valid(sub_viewport):
		return false
	var src: Vector2i = sub_viewport.size
	var win: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = clampf(float(cfg.get("pixel_aspect")), 1.0, 1.2)
	var integer: bool = bool(cfg.get("integer_upscale"))
	return RenderResolutionAudit.sharp_upscale_ok(src, win, aspect, integer)


func _apply_display_glass() -> void:
	if display == null:
		return
	var cfg := _cfg()
	var mode: float = 0.0
	var curve: float = 0.0
	var bloom: float = 0.0
	var bezel_amt: float = 0.0
	var kind: float = 0.0
	if cfg != null:
		mode = float(cfg.get("crt_mode"))
		curve = float(cfg.get("crt_curve"))
		bloom = float(cfg.get("phosphor_bloom"))
		bezel_amt = float(cfg.get("display_bezel"))
		kind = float(cfg.get("display_mode"))
	var look_id := "pixel"
	if cfg != null:
		look_id = _RenderLook.resolve_id(String(cfg.get("render_look")))
	var glass_on: bool = _display_glass_active(cfg)
	if glass_on and not _RenderLook.allows_finish(look_id, "crt"):
		glass_on = false
	var sharp: bool = _sharp_upscale_active(cfg, look_id)
	if not glass_on:
		if sharp and _RenderLook.uses_finish_pass(look_id):
			_apply_finish_pass(look_id)
			_push_sharp_uniforms(_finish_materials.get(look_id) as ShaderMaterial, true)
			display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			return
		if sharp:
			if _display_sharp == null:
				_display_sharp = ShaderMaterial.new()
				_display_sharp.shader = load("res://shaders/display_sharp.gdshader")
			display.material = _display_sharp
			_push_sharp_uniforms(_display_sharp, true)
			display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			return
		var paper: bool = look_id == "pixel" and cfg != null and bool(cfg.get("paper_finish"))
		if paper:
			if _display_paper == null:
				_display_paper = ShaderMaterial.new()
				_display_paper.shader = load("res://shaders/print_paper.gdshader")
			display.material = _display_paper
			_display_paper.set_shader_parameter("display_resolution", get_viewport().get_visible_rect().size)
			_apply_look_filter(look_id)
			return
		display.material = null
		_apply_look_filter(look_id)
		return
	if _display_glass == null:
		_display_glass = ShaderMaterial.new()
		_display_glass.shader = load("res://shaders/display_finish.gdshader")
	display.material = _display_glass
	var win: Vector2 = get_viewport().get_visible_rect().size
	_display_glass.set_shader_parameter("display_resolution", win)
	_display_glass.set_shader_parameter("crt_mode", mode)
	_display_glass.set_shader_parameter("crt_curve", curve)
	_display_glass.set_shader_parameter("phosphor_bloom", bloom)
	_display_glass.set_shader_parameter("bezel", bezel_amt)
	_display_glass.set_shader_parameter("display_mode", kind)
	_push_sharp_uniforms(_display_glass, sharp)
	if sharp:
		display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	else:
		_apply_look_filter(look_id)


func _push_sharp_uniforms(mat: ShaderMaterial, on: bool) -> void:
	if mat == null:
		return
	var src := Vector2.ZERO
	var dst := get_viewport().get_visible_rect().size
	if on and is_instance_valid(sub_viewport):
		src = Vector2(sub_viewport.size)
	_set_post_uniform(mat, &"sharp_src", src)
	_set_post_uniform(mat, &"sharp_dst", dst)


func _display_pixel_scale() -> float:
	if display == null or sub_viewport == null:
		return 1.0
	var src := Vector2(sub_viewport.size)
	if src.x < 1.0 or src.y < 1.0:
		return 1.0
	var dst := display.size
	if dst.x < 2.0:
		dst = get_viewport().get_visible_rect().size
	return minf(dst.x / src.x, dst.y / src.y)


func _sync_photo_grid() -> void:
	var pixel_ok := _display_pixel_scale() >= 4.0
	var show := _photo_framing and _photo_grid \
		and (pixel_ok or _photo_grid_mode != 0)
	if not show:
		if _photo_grid_rect != null and is_instance_valid(_photo_grid_rect):
			_photo_grid_rect.visible = false
		return
	if display == null or sub_viewport == null:
		return
	if _photo_grid_rect == null or not is_instance_valid(_photo_grid_rect):
		_photo_grid_rect = ColorRect.new()
		_photo_grid_rect.name = "PixelGrid"
		_photo_grid_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_photo_grid_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/pixel_grid.gdshader")
		_photo_grid_rect.material = mat
		display.add_child(_photo_grid_rect)
	_photo_grid_rect.visible = true
	var grid_mat := _photo_grid_rect.material as ShaderMaterial
	if grid_mat == null:
		return
	var dst := display.size
	if dst.x < 2.0:
		dst = get_viewport().get_visible_rect().size
	grid_mat.set_shader_parameter("src_size", Vector2(sub_viewport.size))
	grid_mat.set_shader_parameter("dst_size", dst)
	grid_mat.set_shader_parameter("grid_mode", _photo_grid_mode)


func _apply_display_layout() -> void:
	if display == null:
		return
	_sync_pigment_aspect()
	_apply_display_glass()
	# Cover the window on both axes. A kept frame, or integer upscale's
	# centered rect, is what left the black bars on the left and right.
	RenderResolutionAudit.fill_window(get_window())
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.anchor_left = 0.0
	display.anchor_top = 0.0
	display.anchor_right = 1.0
	display.anchor_bottom = 1.0
	var cfg := _cfg()
	var integer := cfg != null and bool(cfg.get("integer_upscale")) \
		and is_instance_valid(sub_viewport)
	if not integer:
		var win_free: Vector2 = get_viewport().get_visible_rect().size
		var pillar_free: Vector2 = _CameraRig.ultrawide_pillar_insets(win_free)
		display.offset_left = pillar_free.x
		display.offset_top = 0.0
		display.offset_right = -pillar_free.y
		display.offset_bottom = 0.0
		if pillar_free.x > 0.5:
			var gutter_free := _ensure_letterbox()
			gutter_free.color = _integer_letterbox_color()
			gutter_free.visible = true
		elif _letterbox != null and is_instance_valid(_letterbox):
			_letterbox.visible = false
		var src_size := Vector2i.ZERO
		if is_instance_valid(sub_viewport):
			src_size = sub_viewport.size
		_push_display_scale(win_free, src_size)
		_push_finish_resolution(win_free)
		_sync_photo_grid()
		if _cinema_active:
			_set_photo_letterbox(true)
		elif _photo_framing and _PhotoMode.aspect_for_crop_guide(_photo_crop_guide) > 0.01:
			_set_photo_letterbox(true)
		_sync_camera_fov_for_window()
		return
	# BEAUTY_2000 #0506. Largest whole multiple of the internal frame, centred.
	var src: Vector2i = sub_viewport.size
	var win: Vector2 = get_viewport().get_visible_rect().size
	var aspect := 1.0 if cfg == null else clampf(float(cfg.get("pixel_aspect")), 1.0, 1.2)
	var scale := 1
	if src.x > 0 and src.y > 0:
		scale = maxi(1, mini(int(win.x / (float(src.x) * aspect)), int(win.y / float(src.y))))
	var w := float(src.x * scale) * aspect
	var h := float(src.y * scale)
	var margin_x := (win.x - w) * 0.5
	var margin_y := (win.y - h) * 0.5
	var pillar_int: Vector2 = _CameraRig.ultrawide_pillar_insets(win)
	margin_x += pillar_int.x
	display.offset_left = margin_x
	display.offset_top = margin_y
	display.offset_right = -margin_x
	display.offset_bottom = -margin_y
	var letterbox := _ensure_letterbox()
	letterbox.color = _integer_letterbox_color()
	letterbox.visible = true
	_push_display_scale(win, src)
	_push_finish_resolution(win)
	_sync_photo_grid()
	if _cinema_active:
		_set_photo_letterbox(true)
	elif _photo_framing and _PhotoMode.aspect_for_crop_guide(_photo_crop_guide) > 0.01:
		_set_photo_letterbox(true)
	_sync_camera_fov_for_window()


func _sync_pigment_aspect() -> void:
	if _pigment_field == null or not is_instance_valid(_pigment_field):
		return
	if not is_instance_valid(sub_viewport):
		return
	var frame: Vector2i = sub_viewport.size
	if frame.x < 1 or frame.y < 1:
		return
	_pigment_field.call("apply_aspect", float(frame.x) / float(frame.y))


func _push_display_scale(win: Vector2, src: Vector2i) -> void:
	var scale := 4.0
	if src.x > 0 and src.y > 0:
		scale = minf(win.x / float(src.x), win.y / float(src.y))
	_set_post_uniform(_quantize_material(), &"display_scale", scale)


func _integer_letterbox_color() -> Color:
	# VISUAL_TRUTH_500 #393 — continue the room wall into letterbox gutters.
	var cfg := _cfg()
	var wall := Color(0.04, 0.05, 0.06)
	if cfg != null and cfg.has_method("current_environment_profile"):
		var prof: Dictionary = cfg.current_environment_profile()
		var rgb: Variant = prof.get("wall_color", [])
		if rgb is Array and (rgb as Array).size() >= 3:
			var arr: Array = rgb as Array
			wall = Color8(int(arr[0]), int(arr[1]), int(arr[2]))
	wall = wall.darkened(0.48)
	var luma: float = wall.r * 0.299 + wall.g * 0.587 + wall.b * 0.114
	wall = wall.lerp(Color(luma, luma, luma), 0.52)
	if cfg != null:
		var look_id := _RenderLook.resolve_id(String(cfg.get("render_look")))
		if look_id != "pixel":
			wall = wall.lerp(Color(0.07, 0.07, 0.09), 0.18)
	return wall


func _ensure_letterbox() -> ColorRect:
	if _letterbox != null and is_instance_valid(_letterbox):
		return _letterbox
	_letterbox = ColorRect.new()
	_letterbox.name = "IntegerLetterbox"
	_letterbox.color = _integer_letterbox_color()
	_letterbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_letterbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox.visible = false
	if display != null:
		display.add_sibling(_letterbox)
		display.move_to_front()
	else:
		add_child(_letterbox)
	return _letterbox


func _push_finish_resolution(win: Vector2) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var look_id := _RenderLook.resolve_id(String(cfg.get("render_look")))
	var finish: ShaderMaterial = _finish_materials.get(look_id) as ShaderMaterial
	_set_post_uniform(finish, &"display_resolution", win)


# Cached display safe-area padding (left, top, right, bottom) in viewport
# pixels. Zero on desktop; on a notched phone this is what keeps the stats bar
# out from under the cutout and the footer above the home indicator.
func _safe_pad() -> Vector4:
	return SafeArea.insets(get_viewport())


# VISUAL_TRUTH #462 — replace main.tscn's desktop offset_top≈52 /
# offset_right≈−72 literals with live safe-area insets before the first paint.
func _apply_safe_area() -> void:
	var pad: Vector4 = _safe_pad()
	if left_cluster != null:
		left_cluster.offset_left = 8.0 + pad.x
		left_cluster.offset_top = 6.0 + pad.y
	if top_hud != null:
		top_hud.offset_bottom = PanelTheme.HUD_TOP + pad.y
	if stats_bar != null:
		var w: float = get_viewport().get_visible_rect().size.x
		if left_cluster != null:
			left_cluster.reset_size()
		var cluster_w: float = 0.0
		if left_cluster != null:
			cluster_w = maxf(left_cluster.size.x,
				left_cluster.get_combined_minimum_size().x)
		var left_inset: float = HudLayout.stats_left_inset(
			8.0 + pad.x, cluster_w, pad.x, w)
		if _aquascape != null and _aquascape.is_active:
			left_inset = _aquascape_workbench_left() + _aquascape_workbench_width() + 8.0
		var portal_open: bool = portal_container != null and portal_container.visible
		var above_layout: bool = _portal_layout == PortalLayout.ABOVE
		var right_cap: float = PanelTheme.portal_chrome_inset(portal_open, above_layout)
		stats_bar.offset_left = left_inset
		stats_bar.offset_right = -(right_cap + pad.z)
		stats_bar.offset_top = 4.0 + pad.y
		stats_bar.offset_bottom = stats_bar.offset_top + 46.0
		stats_bar.clip_contents = true


func _rail_edge_inset() -> float:
	var pad: Vector4 = _safe_pad()
	if _rail_dock == "bottom":
		return PanelTheme.EDGE_MARGIN + 4.0 + pad.z
	return PanelTheme.rail_chrome_inset(get_viewport()) + pad.z


func _hud_bottom_inset() -> float:
	var pad_b: float = _safe_pad().w
	if _rail_dock == "bottom":
		return PanelTheme.FOOTER_HEIGHT + PanelTheme.RAIL_BOTTOM_HEIGHT + pad_b
	return PanelTheme.FOOTER_HEIGHT + pad_b


func _want_bottom_rail(_vp: Vector2) -> bool:
	# Keep controls as a true right-side vertical rail on mobile portrait.
	# The old bottom dock read as "landscape" and hid options from the right.
	return false


func _oriented_mobile_render_size(base_w: int, base_h: int) -> Vector2i:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return Vector2i(base_w, base_h)
	var portrait: bool = vp.y > vp.x * 1.02
	var base_landscape: bool = base_w >= base_h
	if portrait and base_landscape:
		return Vector2i(base_h, base_w)
	if not portrait and not base_landscape:
		return Vector2i(base_h, base_w)
	return Vector2i(base_w, base_h)


func _apply_mobile_render_orientation_if_needed() -> void:
	if not _is_mobile():
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var portrait: bool = vp.y > vp.x * 1.02
	var current: int = 1 if portrait else 0
	if current == _mobile_render_orientation:
		return
	_mobile_render_orientation = current
	_apply_render_config()


func _setup_hud_styling() -> void:
	if left_cluster != null:
		left_cluster.add_theme_stylebox_override("panel",
			PanelTheme.make_hud_cluster_style())
	if stats_bar != null:
		stats_bar.add_theme_stylebox_override("panel",
			PanelTheme.make_hud_cluster_style())
	if right_cluster != null:
		right_cluster.add_theme_stylebox_override("panel",
			PanelTheme.make_rail_cluster_style())

	var left_buttons: Array[Button] = []
	if menu_button != null:
		left_buttons.append(menu_button)
	for btn in left_buttons:
		PanelTheme.style_hud_toggle_button(btn)
	if menu_button != null:
		UiIcons.apply_rail_button(menu_button, "menu", _is_mobile())

	_rail_vbox = right_cluster.get_node_or_null("VBox") as VBoxContainer if right_cluster != null else null
	if _rail_vbox != null:
		_rail_vbox.add_theme_constant_override("separation", 8)
	if _rail_hbox == null and right_cluster != null:
		_rail_hbox = HBoxContainer.new()
		_rail_hbox.name = "RailHBox"
		_rail_hbox.add_theme_constant_override("separation", 4)
		_rail_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		_rail_hbox.visible = false
		right_cluster.add_child(_rail_hbox)

	var rail_buttons: Array[Button] = _ordered_rail_buttons()
	for btn in rail_buttons:
		PanelTheme.style_rail_button(btn, false)
	_apply_rail_button_labels(false)

	var divider: HSeparator = right_cluster.get_node_or_null("VBox/RailDivider") as HSeparator \
		if right_cluster != null else null
	if divider != null:
		divider.add_theme_stylebox_override("separator", PanelTheme.hud_rail_divider_stylebox())


func _sync_rail_toggles() -> void:
	var h: int = 0
	h = h * 31 + _follow_mode
	h = h * 31 + int(_aquascape.is_active)
	h = h * 31 + int(settings_panel != null and settings_panel.visible)
	h = h * 31 + int(render_panel != null and render_panel.visible)
	h = h * 31 + int(sound_panel != null and sound_panel.visible)
	h = h * 31 + int(is_instance_valid(_light_panel) and _light_panel.visible)
	h = h * 31 + int(adopt_panel != null and adopt_panel.visible)
	h = h * 31 + int(library_panel != null and library_panel.visible)
	h = h * 31 + int(creature_creator_panel != null and creature_creator_panel.visible)
	h = h * 31 + int(_notifications_panel != null and _notifications_panel.visible)
	if h == _last_rail_sync_hash:
		return
	_last_rail_sync_hash = h
	if _rail_create_btn != null:
		var create_on: bool = (creature_creator_panel != null and creature_creator_panel.visible) \
			or (adopt_panel != null and adopt_panel.visible) \
			or (library_panel != null and library_panel.visible)
		PanelTheme.style_rail_button(_rail_create_btn, create_on)
		UiIcons.apply_rail_button(_rail_create_btn, "create", _is_mobile())
	if _rail_world_btn != null:
		PanelTheme.style_rail_button(_rail_world_btn, _follow_mode == FollowMode.PIP or _aquascape.is_active)
		UiIcons.apply_rail_button(_rail_world_btn, "world", _is_mobile())
	if _rail_appearance_btn != null:
		var look_on: bool = (is_instance_valid(_light_panel) and _light_panel.visible) \
			or (render_panel != null and render_panel.visible) \
			or (sound_panel != null and sound_panel.visible)
		PanelTheme.style_rail_button(_rail_appearance_btn, look_on)
		UiIcons.apply_rail_button(_rail_appearance_btn, "appearance", _is_mobile())
	if _rail_system_btn != null:
		PanelTheme.style_rail_button(_rail_system_btn,
			settings_panel != null and settings_panel.visible)
		UiIcons.apply_rail_button(_rail_system_btn, "system", _is_mobile())
	_update_notification_badge()
	_apply_rail_button_labels(_rail_dock == "bottom")


func _ordered_rail_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for btn in [
		_rail_create_btn, _rail_world_btn, _rail_appearance_btn,
		_rail_system_btn, _rail_alerts_btn,
	]:
		if btn != null:
			out.append(btn)
	return out


func _apply_rail_button_labels(force_short: bool) -> void:
	var short: bool = force_short or _is_mobile()
	if portal_toggle != null:
		UiIcons.apply_rail_button(portal_toggle, "portal", short)
	if aquascape_toggle != null:
		UiIcons.apply_rail_button(aquascape_toggle, "aquascape", short)
	if creature_creator_toggle != null:
		UiIcons.apply_rail_button(creature_creator_toggle, "creator", short)
	if adopt_toggle != null:
		UiIcons.apply_rail_button(adopt_toggle, "adopt", short)
	if library_toggle != null:
		UiIcons.apply_rail_button(library_toggle, "library", short)
	if notifications_toggle != null:
		UiIcons.apply_rail_button(notifications_toggle, "notifications", short)
	if render_toggle != null:
		UiIcons.apply_rail_button(render_toggle, "render", short)
	if sound_toggle != null:
		UiIcons.apply_rail_button(sound_toggle, "sound", short)
	if settings_toggle != null:
		UiIcons.apply_rail_button(settings_toggle, "settings", short)


func _apply_rail_dock_layout() -> void:
	if right_rail == null or right_cluster == null or _rail_vbox == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var dock: String = "bottom" if _want_bottom_rail(vp) else "right"
	if dock != _rail_dock:
		_rail_dock = dock
		var rail_target: BoxContainer = _rail_vbox
		var source: BoxContainer = _rail_hbox
		if dock == "bottom":
			rail_target = _rail_hbox
			source = _rail_vbox
		if dock == "bottom" and _rail_spacer == null:
			_rail_spacer = Control.new()
			_rail_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_rail_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for btn in _ordered_rail_buttons():
			if btn.get_parent() == source:
				source.remove_child(btn)
				rail_target.add_child(btn)
		if dock == "bottom":
			if _rail_spacer != null and _rail_spacer.get_parent() != _rail_hbox:
				var idx: int = mini(5, _rail_hbox.get_child_count())
				_rail_hbox.add_child(_rail_spacer)
				_rail_hbox.move_child(_rail_spacer, idx)
			_rail_vbox.visible = false
			_rail_hbox.visible = true
		else:
			if _rail_spacer != null and _rail_spacer.get_parent() == _rail_hbox:
				_rail_hbox.remove_child(_rail_spacer)
			_rail_hbox.visible = false
			_rail_vbox.visible = true
		_apply_rail_button_labels(dock == "bottom")

	var pad: Vector4 = _safe_pad()
	if dock == "bottom":
		right_rail.anchor_left = 0.0
		right_rail.anchor_top = 1.0
		right_rail.anchor_right = 1.0
		right_rail.anchor_bottom = 1.0
		right_rail.offset_left = PanelTheme.EDGE_MARGIN + pad.x
		right_rail.offset_top = -(PanelTheme.RAIL_BOTTOM_HEIGHT + pad.w)
		right_rail.offset_right = -(PanelTheme.EDGE_MARGIN + pad.z)
		right_rail.offset_bottom = -(PanelTheme.EDGE_MARGIN + pad.w)
	else:
		var compact: bool = _hud_layout == "compact"
		right_rail.anchor_left = 1.0
		right_rail.anchor_top = 0.0
		right_rail.anchor_right = 1.0
		right_rail.anchor_bottom = 1.0
		# Rail width follows the touch-sized buttons (identity on desktop).
		var btn_edge: float = PanelTheme.rail_button_size(get_viewport())
		var gutter: float = 4.0 if compact else 8.0
		var rail_w: float = maxf(56.0 if compact else 64.0, btn_edge + gutter * 2.0)
		right_rail.offset_left = -(rail_w + pad.z)
		# Between the MEASURED top bar and footer: the old -40 bottom ran the
		# cluster 8 px into the 56 px footer.
		var vp_r: Vector2 = get_viewport().get_visible_rect().size
		right_rail.offset_top = maxf((44.0 if compact else 48.0) + pad.y,
			_measured_top_bar_bottom() + HudLayout.GAP)
		right_rail.offset_right = -(gutter + pad.z)
		# Extra HudLayout.GAP so FooterBar×RightRail never inter-overlap at
		# narrow desktop widths (ledger #007 residual).
		right_rail.offset_bottom = -maxf((80.0 if compact else 48.0) + pad.w,
			_measured_footer_h(vp_r) + HudLayout.GAP * 2.0)


# ---- HUD regions ----------------------------------------------------------
#
# Everything the HUD layers over the render goes into ONE HudLayout region
# (see hud_layout.gd): the two side columns, the bottom-left stack (toasts +
# follow-thought strip + say box), the bottom-centre slot (feed hint, status
# toast, onboarding nudge) and the centred modal. The regions are computed
# from the MEASURED top bar, footer and rail - the literals they replace
# (HUD_TOP 44, FOOTER_HEIGHT 48, rail anchor - 210) were each 6-30 px wrong.
# UiPanelManager owns which panel holds a region; main only feeds it rects.
var _ui_regions_pending: bool = false


func _measured_top_bar_bottom() -> float:
	var b: float = PanelTheme.HUD_TOP + _safe_pad().y
	for n in [left_cluster, stats_bar]:
		var c: Control = n as Control
		if c != null and c.is_visible_in_tree() and c.size.y > 1.0:
			b = maxf(b, c.get_global_rect().end.y)
	return b


func _measured_footer_h(vp: Vector2) -> float:
	var h: float = PanelTheme.FOOTER_HEIGHT + _safe_pad().w
	if footer_bar != null and footer_bar.is_visible_in_tree() and footer_bar.size.y > 1.0:
		h = maxf(h, vp.y - footer_bar.get_global_rect().position.y)
	return h


func _measured_rail_left() -> float:
	var rc: Control = get_node_or_null("RightRail/RightCluster") as Control
	if rc != null and rc.is_visible_in_tree() and rc.size.x > 1.0:
		return rc.get_global_rect().position.x
	return -1.0


func _ui_regions() -> Dictionary:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var left_open: bool = _ui_panels != null and _ui_panels.is_region_open(HudLayout.LEFT_COLUMN)
	var right_open: bool = _ui_panels != null and _ui_panels.is_region_open(HudLayout.RIGHT_COLUMN)
	var left_extent: float = 0.0
	var right_extent: float = 0.0
	if left_open:
		var lc: Control = _ui_panels.control_of(_ui_panels.open_in(HudLayout.LEFT_COLUMN))
		if lc != null:
			left_extent = lc.get_global_rect().end.x
	if right_open:
		var rc: Control = _ui_panels.control_of(_ui_panels.open_in(HudLayout.RIGHT_COLUMN))
		if rc != null:
			right_extent = rc.get_global_rect().position.x
	return HudLayout.regions(vp, _safe_pad(), _rail_dock, _measured_top_bar_bottom(),
		_measured_footer_h(vp), _measured_rail_left(), left_open, right_open,
		left_extent, right_extent)


# True when the keeper say box should regain focus after a centre modal
# hides the thought strip — focused, draft text, or an open conversation.
func _keeper_mid_conversation() -> bool:
	if _keeper_say_edit == null or not is_instance_valid(_keeper_say_edit):
		return false
	if not _keeper_say_edit.visible:
		return false
	if _keeper_say_edit.has_focus():
		return true
	if _keeper_say_edit.text.strip_edges() != "":
		return true
	return not _keeper_history.is_empty()


# While a centred modal (and its scrim) is up, the bottom band's contents
# would only show through the scrim, under the modal: step them aside and
# bring them back when it closes.
func _hide_for_modal(c: Control, hide: bool) -> void:
	if c == null or not is_instance_valid(c):
		return
	if hide and c.visible:
		# Hiding a focused LineEdit drops focus; remember mid-conversation
		# so we can restore after the modal closes.
		if c == _follow_thought_strip and _keeper_mid_conversation():
			c.set_meta("_restore_keeper_focus", true)
		c.visible = false
		c.set_meta("_hidden_for_modal", true)
	elif not hide and bool(c.get_meta("_hidden_for_modal", false)):
		c.remove_meta("_hidden_for_modal")
		c.visible = true
		if c == _follow_thought_strip and bool(c.get_meta("_restore_keeper_focus", false)):
			c.remove_meta("_restore_keeper_focus")
			if _keeper_say_edit != null and is_instance_valid(_keeper_say_edit) \
					and _keeper_say_edit.visible:
				_keeper_say_edit.call_deferred("grab_focus")


# Every HUD panel, in its region. Idempotent - re-run on each layout so a
# lazily built panel joins the moment it exists.
func _register_ui_panels(vp: Vector2) -> void:
	if _ui_panels == null:
		return
	var right: String = HudLayout.RIGHT_COLUMN
	var left: String = HudLayout.LEFT_COLUMN
	var modal: String = HudLayout.CENTRE_MODAL
	if settings_panel != null:
		_ui_panels.register(UiPanelManager.SIDE_SETTINGS, settings_panel, right)
	if render_panel != null:
		_ui_panels.register(UiPanelManager.SIDE_RENDER, render_panel, right)
	if sound_panel != null:
		_ui_panels.register(UiPanelManager.SIDE_SOUND, sound_panel, right)
	if is_instance_valid(_light_panel):
		_ui_panels.register(UiPanelManager.SIDE_LIGHT, _light_panel, right)
	if _notifications_panel != null:
		_ui_panels.register(UiPanelManager.SIDE_NOTIFICATIONS, _notifications_panel, right)
	if _camera_views_panel != null:
		_ui_panels.register(UiPanelManager.PANEL_CAMERA_VIEWS, _camera_views_panel, right,
			Vector2.ZERO, _close_camera_views_panel)
	if _residents_panel != null:
		_ui_panels.register(UiPanelManager.PANEL_RESIDENTS, _residents_panel, left,
			Vector2.ZERO, _close_residents_panel)
	if _mind_panel != null:
		_ui_panels.register(UiPanelManager.PANEL_MIND, _mind_panel, left,
			Vector2.ZERO, close_mind_panel)
	if _chronicle_panel != null:
		_ui_panels.register(UiPanelManager.PANEL_CHRONICLE, _chronicle_panel, left,
			Vector2.ZERO, close_chronicle_panel)
	if _milestones_panel != null:
		_ui_panels.register(UiPanelManager.PANEL_MILESTONES, _milestones_panel, left,
			Vector2.ZERO, close_milestones_panel)
	# Modals: centred, clamped to the viewport minus margins, scrim behind.
	if library_panel != null:
		_ui_panels.register(UiPanelManager.MODAL_LIBRARY, library_panel, modal,
			Vector2(clampf(vp.x * 0.86, 600.0, 1340.0), clampf(vp.y * 0.88, 440.0, 920.0)))
	if creature_creator_panel != null:
		_ui_panels.register(UiPanelManager.MODAL_CREATOR, creature_creator_panel, modal,
			Vector2(clampf(vp.x * 0.55, 560.0, 860.0), clampf(vp.y * 0.66, 420.0, 640.0)))
	if adopt_panel != null:
		_ui_panels.register(UiPanelManager.MODAL_ADOPT, adopt_panel, modal,
			Vector2(clampf(minf(vp.x * 0.42, 480.0), 320.0, 480.0),
				clampf(vp.y * 0.52, 360.0, 520.0)))
	if _vessel_picker != null:
		_ui_panels.register(UiPanelManager.MODAL_VESSEL, _vessel_picker, modal,
			Vector2(clampf(vp.x * 0.62, 520.0, 900.0), clampf(vp.y * 0.78, 420.0, 860.0)),
			close_vessel_picker)


# A registered panel opened or closed: the bottom band, the portal card and
# the rail toggles depend on which columns are occupied. Coalesced to one
# pass per frame (several panels can change in one exclusivity sweep).
func _on_ui_regions_changed() -> void:
	if _ui_regions_pending:
		return
	_ui_regions_pending = true
	call_deferred("_flush_ui_regions_changed")


func _flush_ui_regions_changed() -> void:
	_ui_regions_pending = false
	if _ui_panels != null:
		_ui_panels.relayout(_ui_regions())
	_relayout_bottom_stacks()
	_place_portal_card()
	_sync_rail_toggles()
	# HOLISTIC #022 — keep the tank in the usable centre while a side panel
	# is open; restore the player's framing on close (never a hard reset).
	_sync_camera_to_available_center()


# Side-panel framing: stash the player's orbit when a column first opens,
# bias the target into HudLayout.AVAILABLE_CENTER, and restore on close.
func _sync_camera_to_available_center() -> void:
	if camera == null or _current_projection_id != "perspective":
		return
	# Don't fight aquascape's own camera stash, cinematic follow, or modals.
	if _aquascape != null and _aquascape.is_active:
		return
	if _follow_mode == FollowMode.CINEMATIC:
		return
	var left_open: bool = _ui_panels != null and _ui_panels.is_region_open(HudLayout.LEFT_COLUMN)
	var right_open: bool = _ui_panels != null and _ui_panels.is_region_open(HudLayout.RIGHT_COLUMN)
	var side_open: bool = left_open or right_open
	if side_open:
		if _panel_framing_suppressed:
			return
		if not _panel_framing_active:
			_panel_framing_stash = {
				"target": target,
				"radius": radius,
				"yaw": yaw,
				"pitch": pitch,
			}
			_panel_framing_active = true
		_apply_available_center_framing()
	else:
		_panel_framing_suppressed = false
		if _panel_framing_active:
			var s: Dictionary = _panel_framing_stash
			if not s.is_empty():
				radius = float(s.get("radius", radius))
				yaw = float(s.get("yaw", yaw))
				pitch = float(s.get("pitch", pitch))
				_ease_camera_target(s.get("target", target) as Vector3)
			_panel_framing_stash.clear()
			_panel_framing_active = false


func _apply_available_center_framing() -> void:
	if not _panel_framing_active or _panel_framing_stash.is_empty() or camera == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var regions: Dictionary = _ui_regions()
	var bias: Vector2 = HudLayout.available_center_bias(regions, vp)
	var full_aspect: float = vp.x / maxf(1.0, vp.y)
	var avail_aspect: float = HudLayout.available_aspect(regions, full_aspect)
	var base_t: Vector3 = _panel_framing_stash["target"] as Vector3
	var base_r: float = float(_panel_framing_stash["radius"])
	var r_scale: float = CameraController.available_center_radius_scale(avail_aspect, full_aspect)
	radius = clampf(base_r * r_scale, MIN_RADIUS, MAX_RADIUS)
	# Basis from the stashed orbit so the nudge is stable across frames.
	var eye: Vector3 = CameraController.eye_position(base_t,
		float(_panel_framing_stash["yaw"]), float(_panel_framing_stash["pitch"]), radius)
	var forward: Vector3 = (base_t - eye).normalized()
	var right: Vector3 = forward.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var up: Vector3 = right.cross(forward).normalized()
	var fov: float = float(camera.fov)
	var goal: Vector3 = CameraController.available_center_target(
		base_t, bias, right, up, radius, fov, full_aspect)
	yaw = float(_panel_framing_stash["yaw"])
	pitch = float(_panel_framing_stash["pitch"])
	_ease_camera_target(goal)


# Split BOTTOM_LEFT_STACK: the notification toasts own its bottom while any
# are showing, the follow-thought strip + say box sit directly above them.
func _bottom_stack_rects(regions: Dictionary) -> Dictionary:
	var stack: Rect2 = regions[HudLayout.BOTTOM_LEFT_STACK]
	if _notification_toast_active > 0:
		# Existing toasts keep their own band even before the input gains
		# focus. The transcript scrolls above them until they clear.
		return HudLayout.bottom_stack_rects(stack)
	var strip := Rect2(stack.position.x, stack.position.y, stack.size.x, stack.size.y)
	var th: float = minf(PanelTheme.TOAST_STACK_H, stack.size.y)
	var toasts := Rect2(stack.position.x, stack.end.y - th,
			minf(PanelTheme.TOAST_STACK_W, stack.size.x), th)
	return {"toasts": toasts, "strip": strip}


func _relayout_bottom_stacks() -> void:
	var regions: Dictionary = _ui_regions()
	var modal_up: bool = _ui_panels != null and _ui_panels.is_region_open(HudLayout.CENTRE_MODAL)
	_hide_for_modal(_follow_thought_strip, modal_up)
	_hide_for_modal(_notifications_toast_layer, modal_up)
	if _onboarding != null:
		for key in ["_nudge_panel", "_caption_label"]:
			var ov: Variant = _onboarding.get(key)
			if is_instance_valid(ov) and ov is Control:
				_hide_for_modal(ov as Control, modal_up)
	if modal_up:
		for c in [_status_toast, _feed_toast_panel]:
			if c != null and is_instance_valid(c):
				(c as Control).visible = false
	_relayout_toast_stack_in(regions)
	_layout_follow_thought_strip_in(regions)
	_relayout_bottom_centre(regions[HudLayout.BOTTOM_CENTRE])
	_place_workspace_inspector(regions)


func _relayout_toast_stack() -> void:
	_relayout_toast_stack_in(_ui_regions())


func _relayout_toast_stack_in(regions: Dictionary) -> void:
	if _notifications_toast_layer == null \
			or not is_instance_valid(_notifications_toast_layer):
		return
	HudLayout.place(_notifications_toast_layer, _bottom_stack_rects(regions)["toasts"])
	_notifications_toast_layer.z_index = PanelTheme.Z_STACK
	ToastStack.relayout(_notifications_toast_layer)


# BOTTOM_CENTRE is one queue: the onboarding nudge (interactive) sits at the
# bottom, then the status toast, then the feed hint; each is clamped to the
# slot's width and whatever no longer fits (only the feed hint can) waits.
# The feed and status toasts used to share one hard-coded spot and draw on
# top of each other; the nudge was a full-width bar across the rail.
func _relayout_bottom_centre(r: Rect2) -> void:
	if _ui_panels != null and _ui_panels.is_region_open(HudLayout.CENTRE_MODAL):
		for c in [_status_toast, _feed_toast_panel]:
			if c != null and is_instance_valid(c):
				(c as Control).visible = false
		return
	var items: Array[Control] = []
	var nudge: Control = null
	var caption: Control = null
	if _onboarding != null:
		var nv: Variant = _onboarding.get("_nudge_panel")
		if is_instance_valid(nv) and nv is Control and (nv as Control).visible:
			nudge = nv as Control
			items.append(nudge)
	if _status_toast != null and is_instance_valid(_status_toast) and _status_toast.visible:
		items.append(_status_toast)
	if _onboarding != null:
		var cv: Variant = _onboarding.get("_caption_label")
		if is_instance_valid(cv) and cv is Control and (cv as Control).visible:
			caption = cv as Control
			items.append(caption)
	if _feed_toast_panel != null and is_instance_valid(_feed_toast_panel) \
			and _feed_toast_panel.visible:
		items.append(_feed_toast_panel)
	var y: float = r.end.y
	for c in items:
		var ms: Vector2 = c.get_combined_minimum_size()
		var want_w: float = r.size.x if c == nudge else (440.0 if c == _feed_toast_panel else 360.0)
		var w: float = minf(r.size.x, maxf(ms.x, want_w))
		# An autowrap label reports its minimum height for the width it had
		# BEFORE this placement (the nudge came out 1177 px tall): measure
		# the text at the slot width instead, and re-run once it has settled.
		var h: float = maxf(minf(ms.y, r.size.y), 1.0)
		if c is Label:
			h = maxf(1.0, _label_text_h(c as Label, w, 2))
		if not c.minimum_size_changed.is_connected(_queue_bottom_centre):
			c.minimum_size_changed.connect(_queue_bottom_centre)
		if y - h < r.position.y - 0.5 and (c == _feed_toast_panel or c == caption):
			c.visible = false
			continue
		HudLayout.place(c, Rect2(r.position.x + (r.size.x - w) * 0.5, y - h, w, h))
		c.z_index = PanelTheme.Z_CENTRE_TOAST
		y -= h + HudLayout.GAP


var _bottom_centre_pending: bool = false


func _queue_bottom_centre() -> void:
	if _bottom_centre_pending:
		return
	_bottom_centre_pending = true
	call_deferred("_flush_bottom_centre")


func _flush_bottom_centre() -> void:
	_bottom_centre_pending = false
	_relayout_bottom_centre(_ui_regions()[HudLayout.BOTTOM_CENTRE])


# Debug inner-life readout: the free top of the left column (above the
# bottom stack), and out of the way entirely while a left panel is open. It
# used to sit at a literal (12, 12) - across the top bar and the column.
func _place_workspace_inspector(regions: Dictionary) -> void:
	if _workspace_inspector == null or not is_instance_valid(_workspace_inspector):
		return
	if _ui_panels != null and _ui_panels.is_region_open(HudLayout.LEFT_COLUMN):
		_workspace_inspector.visible = false
		return
	var col: Rect2 = regions[HudLayout.LEFT_COLUMN]
	var stack: Rect2 = regions[HudLayout.BOTTOM_LEFT_STACK]
	var bottom: float = col.end.y
	if stack.position.x < col.end.x:
		bottom = minf(bottom, stack.position.y - HudLayout.GAP)
	var r := Rect2(col.position, Vector2(col.size.x, maxf(0.0, bottom - col.position.y)))
	var font: Font = _workspace_inspector.get_theme_font("font")
	var fs: int = _workspace_inspector.get_theme_font_size("font_size")
	var line_h: float = font.get_height(fs) + float(_workspace_inspector.get_theme_constant("line_spacing"))
	_workspace_inspector.max_lines_visible = maxi(1, int(floor(r.size.y / maxf(1.0, line_h))))
	_workspace_inspector.custom_minimum_size = Vector2(r.size.x, 0.0)
	HudLayout.place(_workspace_inspector, r)


func _apply_panel_layout() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_register_ui_panels(vp)
	var regions: Dictionary = _ui_regions()
	if _ui_panels != null:
		_ui_panels.relayout(regions)
	var col: Rect2 = regions[HudLayout.LEFT_COLUMN]
	var top: float = col.position.y
	var bottom: float = vp.y - col.end.y

	_relayout_bottom_stacks()

	if aquascape_palette != null:
		var work_w: float = _aquascape_workbench_width()
		var work_left: float = _aquascape_workbench_left()
		aquascape_palette.anchor_left = 0.0
		aquascape_palette.anchor_top = 0.0
		aquascape_palette.anchor_right = 0.0
		aquascape_palette.anchor_bottom = 1.0
		aquascape_palette.offset_left = work_left
		aquascape_palette.offset_top = top
		aquascape_palette.offset_right = work_left + work_w
		aquascape_palette.offset_bottom = -bottom
	_sync_aquascape_view_bar()

	# The glass follow-card owns its own geometry (size depends on the chosen
	# porthole layout); re-apply it on resize rather than forcing a square here.
	if portal_container != null:
		_relayout_portal()


func _apply_hud_layout() -> void:
	if top_hud == null or stats_bar == null:
		return
	var w: float = get_viewport().get_visible_rect().size.x
	var is_touch: bool = _is_mobile()

	var layout: String = HudLayout.layout_for(w, is_touch)
	var layout_changed: bool = layout != _hud_layout
	if layout_changed:
		_hud_layout = layout

	for chip in _chips.values():
		var s: Label = (chip as Control).get_meta("sublabel_label", null) as Label
		if s != null:
			s.visible = layout == "wide" and not _aquascape.is_active

	var aqua_build: bool = _aquascape.is_active
	var compact_only_chips := ["shrimp", "snails", "morphs"]
	var aqua_hidden := ["fish", "flora", "shrimp", "snails", "morphs"]
	for k in _chips.keys():
		var chip: Control = _chips.get(k, null) as Control
		if chip == null:
			continue
		if aqua_build and k in aqua_hidden:
			chip.visible = false
		elif layout == "compact" and k in compact_only_chips:
			chip.visible = false
		elif k != "alert":
			chip.visible = true

	_apply_safe_area()
	if left_cluster != null:
		# The cluster is not inside a container, so a zero rect never grows to
		# fit Menu and Focus. Clicks miss them until the rect matches the buttons.
		left_cluster.reset_size()

	if layout_changed:
		_render_header()
	_apply_ecology_hud_layout()
	_fit_stat_chips()
	_layout_photo_chrome()


var _cycle_banner: Label = null
var _cycle_banner_dismissed: bool = false


func _ensure_cycle_banner() -> void:
	if _cycle_banner != null:
		return
	_cycle_banner = Label.new()
	_cycle_banner.visible = false
	_cycle_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cycle_banner.add_theme_font_size_override("font_size", 12)
	_cycle_banner.add_theme_color_override("font_color", Color(0.82, 0.92, 0.85, 1.0))
	_cycle_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_cycle_banner.offset_top = 46.0
	_cycle_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_cycle_banner.gui_input.connect(_on_cycle_banner_input)
	add_child(_cycle_banner)


func _on_cycle_banner_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		_cycle_banner_dismissed = true
		var saves := AppServices.tank_saves()
		if saves != null:
			_set_global_pref("cycle_banner_dismissed_%d" % int(saves.active_slot), true)
		_refresh_cycle_banner()


func _refresh_cycle_banner() -> void:
	_ensure_cycle_banner()
	var saves := AppServices.tank_saves()
	if saves != null:
		_cycle_banner_dismissed = bool(_global_pref(
			"cycle_banner_dismissed_%d" % int(saves.active_slot), false))
	if _cycle_banner_dismissed:
		_cycle_banner.visible = false
		return
	var mode: String = String(_stats.get("hud_mode", ""))
	var banner: String = String(_stats.get("cycle_banner", ""))
	if mode != "cycle" or banner.is_empty():
		_cycle_banner.visible = false
		return
	_cycle_banner.text = banner + "  (tap to dismiss)"
	_cycle_banner.visible = true


func _apply_ecology_hud_layout() -> void:
	if _chips.is_empty():
		return
	var mode: String = String(_stats.get("hud_mode", "established"))
	var morphs: int = int(_stats.get("morph_distinct", 0))
	var morph_chip: Control = _chips.get("morphs", null) as Control
	if morph_chip != null and _hud_layout != "compact":
		morph_chip.visible = morphs > 0 or mode != "cycle"


# Chip-tap handler — opens a sparkline popup with the last ~2 minutes of
# history for that metric. The mapping from chip key to the sim's
# population_history key is mostly identity, with a couple of aliases for
# chips that aggregate (e.g. "flora" → plants_alive, "water" → dissolved_o2).
const _CHIP_TO_HISTORY := {
	"fish": "fish_total",
	"shrimp": "shrimp_total",
	"snails": "snails_total",
	"flora": "plants_alive",
	"water": "dissolved_o2",
	"alert": "algae_clusters",
	"state": "cycle_phase",
}


func _on_chip_gui_input(ev: InputEvent, key: String, color: Color) -> void:
	if not (ev is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = ev
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	# Clicking the same chip twice closes the open popup; clicking a different
	# chip swaps the popup over. Both paths funnel through _close_chip_popups
	# so we never leave two modals stacked on top of each other.
	var was_open: bool = _chip_popup_key == key
	_close_chip_popups()
	if was_open:
		return
	# Mood chip opens the story log instead of a sparkline. The aggregate
	# "how is the tank doing" feel routes naturally to "what happened in
	# this tank's life so far."
	if key == "mood":
		_sync_chip_popup_tooltips(true)
		_show_story_popup(color)
		return
	if key == "water":
		_sync_chip_popup_tooltips(true)
		_show_water_chemistry_popup(color)
		return
	if key == "alert":
		_sync_chip_popup_tooltips(true)
		_show_alert_guidance_popup(color)
		return
	if key == "state":
		_sync_chip_popup_tooltips(true)
		_show_history_popup("cycle_phase", key, color)
		return
	var hist_key: String = _CHIP_TO_HISTORY.get(key, "")
	if hist_key == "":
		return  # morphs chip has no sparkline history
	_sync_chip_popup_tooltips(true)
	_show_history_popup(hist_key, key, color)


# Tracks which chip's popup is currently open (mood/water/<history-key>).
# Empty string when nothing is open.
var _chip_popup_key: String = ""


func _close_chip_popups() -> void:
	if _history_popup != null and _history_popup.visible:
		_history_popup.visible = false
	if _story_popup != null and _story_popup.visible:
		_story_popup.visible = false
	if _water_popup != null and _water_popup.visible:
		_water_popup.visible = false
	if _alert_popup != null and _alert_popup.visible:
		_alert_popup.visible = false
	_chip_popup_key = ""
	_sync_chip_popup_tooltips(false)


func _sync_chip_popup_tooltips(suppress: bool) -> void:
	for key in _chips.keys():
		var chip: Control = _chips.get(key) as Control
		if chip == null:
			continue
		chip.tooltip_text = "" if suppress else _chip_tooltip(key)


# Kept as a thin alias: a few non-popup callers still want the chip look.
func _chip_popup_stylebox(accent: Color = PanelTheme.HUD_BORDER) -> StyleBoxFlat:
	return ChipPopup.stylebox(accent)


func _position_chip_popup(panel: Control, chip_key: String) -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var cp := panel as ChipPopup
	if cp != null:
		cp.place_under(_get_chip(chip_key), vp, PanelTheme.HUD_TOP)
		return
	# Non-ChipPopup callers (none today) keep the old centred fallback.
	var sz: Vector2 = panel.size if panel.size.x >= 1.0 else panel.custom_minimum_size
	panel.position = Vector2((vp.x - sz.x) * 0.5, PanelTheme.HUD_TOP + 6.0)


func _history_popup_dimensions(hist_key: String) -> Vector2:
	match hist_key:
		"dissolved_o2", "cycle_phase":
			return Vector2(288, 90)
		"algae_clusters":
			return Vector2(272, 86)
		_:
			return Vector2(248, 78)


func _chip_popup_size_for_lines(line_count: int, min_w: float = 236.0) -> Vector2:
	return ChipPopup.size_for_lines(line_count, min_w)


func _ui_toggle_side(id: String) -> void:
	_prepare_panel_open()
	_ui_panels.toggle_side(id)
	_sync_rail_toggles()


func _ui_toggle_modal(id: String) -> void:
	_prepare_panel_open()
	_ui_panels.toggle_modal(id)
	_sync_rail_toggles()
	_sync_viewport_update_mode(_aquascape.is_active)


func _on_modal_closed(id: String) -> void:
	_ui_panels.notify_modal_closed(id)
	_sync_rail_toggles()
	_sync_viewport_update_mode(_aquascape.is_active)


func _ui_open_side(id: String) -> void:
	_ui_panels.open_side(id)
	_sync_rail_toggles()


func _setup_panel_close_hooks() -> void:
	for panel in [settings_panel, render_panel, sound_panel]:
		if panel != null:
			panel.visibility_changed.connect(_on_managed_panel_visibility_changed)


func _on_managed_panel_visibility_changed() -> void:
	if settings_panel != null and not settings_panel.visible:
		_ui_panels.notify_side_closed(UiPanelManager.SIDE_SETTINGS)
	if render_panel != null and not render_panel.visible:
		_ui_panels.notify_side_closed(UiPanelManager.SIDE_RENDER)
	if sound_panel != null and not sound_panel.visible:
		_ui_panels.notify_side_closed(UiPanelManager.SIDE_SOUND)
	_sync_rail_toggles()


func _open_light_panel_exclusive() -> void:
	_ensure_light_panel()
	if not is_instance_valid(_light_panel):
		return
	_pull_light_panel_values()
	_light_panel.visible = true
	_light_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_panel_layout()
	_sync_light_btn()


func _close_light_panel() -> void:
	_light_day_phase_dragging = false
	if is_instance_valid(_light_panel) and _light_panel.visible:
		_light_panel.visible = false
		_light_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _ui_panels != null:
		_ui_panels.notify_side_closed(UiPanelManager.SIDE_LIGHT)
	_sync_light_btn()


func _open_notifications_panel_exclusive() -> void:
	_ensure_notifications_ui()
	if _notifications_panel == null:
		return
	_notifications_panel.visible = true
	_notifications_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# COMMS #44 — badge honesty: opening marks currently listed rows read.
	_mark_visible_notifications_read()
	_refresh_notifications_panel_view()


func close_notifications_panel() -> void:
	_close_notifications_panel()
	_sync_rail_toggles()


func _close_notifications_panel() -> void:
	if _notifications_panel != null:
		_notifications_panel.visible = false
		_notifications_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _ui_panels != null:
		_ui_panels.notify_side_closed(UiPanelManager.SIDE_NOTIFICATIONS)


func _toggle_notifications_panel() -> void:
	_ui_toggle_side(UiPanelManager.SIDE_NOTIFICATIONS)


func _global_pref(key: String, default_val: Variant) -> Variant:
	var cfg := ConfigFile.new()
	if cfg.load(GLOBAL_PREFS_PATH) == OK:
		return cfg.get_value("app", key, default_val)
	return default_val


func _set_global_pref(key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(GLOBAL_PREFS_PATH)
	cfg.set_value("app", key, value)
	cfg.save(GLOBAL_PREFS_PATH)


func _setup_rail_groups() -> void:
	if _rail_vbox == null:
		return
	# Hide legacy per-feature rail buttons; group flyouts replace them.
	for btn in [
		portal_toggle, aquascape_toggle, creature_creator_toggle,
		adopt_toggle, library_toggle, notifications_toggle,
		_light_btn, render_toggle, sound_toggle, settings_toggle,
	]:
		if btn != null:
			btn.visible = false
	for button_name in [
		"CameraViewsToggle", "ResidentsToggle", "MindToggle",
		"ChronicleToggle", "MilestonesToggle",
	]:
		var direct_button := _rail_vbox.get_node_or_null(button_name) as Control
		if direct_button != null:
			direct_button.hide()
	var divider: HSeparator = right_cluster.get_node_or_null("VBox/RailDivider") as HSeparator \
		if right_cluster != null else null
	if divider != null:
		divider.visible = false

	_rail_create_btn = _make_rail_group_button("create", "Create")
	_rail_world_btn = _make_rail_group_button("world", "World")
	_rail_appearance_btn = _make_rail_group_button("appearance", "Look")
	_rail_system_btn = _make_rail_group_button("system", "System")
	_rail_alerts_btn = _make_rail_group_button("alerts", "Alerts")
	for gb in [_rail_create_btn, _rail_world_btn, _rail_appearance_btn, _rail_system_btn, _rail_alerts_btn]:
		if gb != null:
			_rail_vbox.add_child(gb)

	_rail_flyout = PanelTheme.panel_card("")
	_rail_flyout.name = "RailFlyout"
	_rail_flyout.visible = false
	_rail_flyout.mouse_filter = Control.MOUSE_FILTER_STOP
	_rail_flyout.z_index = PanelTheme.Z_FLYOUT
	add_child(_rail_flyout)
	_rail_flyout_vbox = PanelTheme.panel_card_body(_rail_flyout)
	_rail_flyout_vbox.add_theme_constant_override("separation", PanelTheme.SPACE_1)

	_notif_badge = Label.new()
	_notif_badge.text = ""
	_notif_badge.add_theme_font_size_override("font_size", 9)
	_notif_badge.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	# Keep the count inside the rail button so it can't spill onto the portal card.
	_notif_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_notif_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_notif_badge.offset_left = -22.0
	_notif_badge.offset_right = -2.0
	_notif_badge.offset_top = 1.0
	_notif_badge.offset_bottom = 14.0
	_notif_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notif_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _rail_alerts_btn != null:
		_rail_alerts_btn.add_child(_notif_badge)


func _make_rail_group_button(group_id: String, _label: String) -> Button:
	var btn := Button.new()
	btn.name = "RailGroup_%s" % group_id
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(PanelTheme.RAIL_BUTTON, PanelTheme.RAIL_BUTTON)
	PanelTheme.style_rail_button(btn, false)
	UiIcons.apply_rail_button(btn, group_id, _is_mobile())
	btn.pressed.connect(func(): _toggle_rail_flyout(group_id, btn))
	return btn


func _toggle_rail_flyout(group_id: String, anchor: Button) -> void:
	if _rail_flyout == null or _rail_flyout_vbox == null:
		return
	if _rail_flyout.visible and _rail_flyout.has_meta("group") \
			and String(_rail_flyout.get_meta("group")) == group_id:
		_rail_flyout.visible = false
		return
	_close_chip_popups()
	# remove_child first: a queue_free()d child still counts toward the
	# flyout's minimum size until the frame ends, which mis-sized it.
	for c in _rail_flyout_vbox.get_children():
		_rail_flyout_vbox.remove_child(c)
		c.queue_free()
	_rail_flyout.set_meta("group", group_id)
	var items: Array[Dictionary] = _rail_flyout_items(group_id)
	# Same header as every popover: group name + the × close.
	var flyout_title: String = group_id.capitalize()
	match group_id:
		"create": flyout_title = tr("Create")
		"world": flyout_title = tr("World")
		"appearance": flyout_title = tr("Look")
		"system": flyout_title = tr("System")
		"alerts": flyout_title = tr("Alerts")
	_rail_flyout_vbox.add_child(PanelTheme.make_chip_popup_header(
		flyout_title, func(): _rail_flyout.visible = false))
	for item in items:
		var b := PanelTheme.make_menu_item_button(String(item.get("label", "?")))
		b.tooltip_text = String(item.get("tip", ""))
		b.custom_minimum_size = Vector2(220, 34)
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(func():
			_rail_flyout.visible = false
			var action: Callable = item.get("action")
			if action.is_valid():
				action.call())
		_rail_flyout_vbox.add_child(b)
	_rail_flyout.visible = true
	_place_rail_flyout(anchor)
	# Once more after layout: the flyout's header and items settle their
	# minimum size a frame later, and the clamp must use the real height.
	call_deferred("_place_rail_flyout", anchor)


# Beside the rail cluster (its MEASURED left edge, not anchor.x - 210 with a
# 200 px guess at a 236 px panel), level with the button that opened it, and
# clamped to the work area so a low group never runs under the footer.
func _place_rail_flyout(anchor: Control) -> void:
	if _rail_flyout == null or not is_instance_valid(anchor) or not _rail_flyout.visible:
		return
	var regions: Dictionary = _ui_regions()
	var rail: Rect2 = regions[HudLayout.RAIL]
	var work: Rect2 = regions[HudLayout.LEFT_COLUMN]
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var ms: Vector2 = _rail_flyout.get_combined_minimum_size()
	var grect: Rect2 = anchor.get_global_rect()
	var pos := Vector2.ZERO
	if _rail_dock == "bottom":
		pos.x = clampf(grect.position.x, PanelTheme.EDGE_MARGIN, maxf(PanelTheme.EDGE_MARGIN, vp.x - ms.x - PanelTheme.EDGE_MARGIN))
		pos.y = rail.position.y - HudLayout.GAP - ms.y
	else:
		pos.x = rail.position.x - HudLayout.GAP - ms.x
		pos.y = clampf(grect.position.y, work.position.y, maxf(work.position.y, work.end.y - ms.y))
	HudLayout.place(_rail_flyout, Rect2(pos, ms))


func _rail_flyout_items(group_id: String) -> Array[Dictionary]:
	match group_id:
		"create":
			return [
				{"label": "Creature Creator", "tip": "Design fish, shrimp, plants…",
					"action": func(): _ui_toggle_modal(UiPanelManager.MODAL_CREATOR)},
				{"label": "Adopt fish", "tip": "Free procedurally generated fish (no purchases)",
					"action": func(): _ui_toggle_modal(UiPanelManager.MODAL_ADOPT)},
				{"label": "Life Library", "tip": "Discovered species collection",
					"action": func(): _ui_toggle_modal(UiPanelManager.MODAL_LIBRARY)},
			]
		"world":
			return [
				{"label": "Residents", "tip": "Follow and favorite your creatures (K)",
					"action": _toggle_residents_panel},
				{"label": "Mind", "tip": "What the followed creature is thinking (J)",
					"action": _toggle_mind_panel},
				{"label": "Chronicle", "tip": "The tank’s story in chapters (L)",
					"action": _toggle_chronicle_panel},
				{"label": "Milestones", "tip": "Trophies and goals (Y)",
					"action": _toggle_milestones_panel},
				{"label": "Camera views", "tip": "Presets, projection and field of view (V)",
					"action": _toggle_camera_views_panel},
				{"label": "Aquascape", "tip": "Sculpt substrate and hardscape (B)",
					"action": _toggle_aquascape},
				{"label": "Follow Portal", "tip": "Creature picture-in-picture (C)",
					"action": _toggle_portal},
			]
		"appearance":
			return [
				{"label": "Lighting", "tip": "Sun, day cycle, post-process",
					"action": func(): _ui_toggle_side(UiPanelManager.SIDE_LIGHT)},
				{"label": "Rendering", "tip": "Resolution, fog, MSAA (R)",
					"action": func(): _ui_toggle_side(UiPanelManager.SIDE_RENDER)},
				{"label": "Sound Studio", "tip": "Procedural music (M)",
					"action": func(): _ui_toggle_side(UiPanelManager.SIDE_SOUND)},
			]
		"system":
			return [
				{"label": "Settings", "tip": "Tank shape, stocking, AI (O)",
					"action": func(): _ui_toggle_side(UiPanelManager.SIDE_SETTINGS)},
				{"label": "Info & links", "tip": "Website, bug reports, source code",
					"action": func(): AppLinks.show_info_popup(self)},
			]
		"alerts":
			return [
				{"label": "Notifications", "tip": "Events, discoveries, alerts",
					"action": func(): _ui_toggle_side(UiPanelManager.SIDE_NOTIFICATIONS)},
			]
	return []


func _update_notification_badge() -> void:
	if _notif_badge == null:
		return
	var unread: int = 0
	for n in _notifications:
		if not bool(n.get("read", false)):
			unread += 1
	# COMMS #58 / Wish #664 — saturate at 9+ so a flood never prints "53".
	if unread <= 0:
		_notif_badge.text = ""
	elif unread > 9:
		_notif_badge.text = "9+"
	else:
		_notif_badge.text = str(unread)
	if _rail_alerts_btn != null:
		PanelTheme.style_rail_button(_rail_alerts_btn, unread > 0)
		UiIcons.apply_rail_button(_rail_alerts_btn, "alerts", _is_mobile())


func _ensure_notifications_ui() -> void:
	if _notifications_panel != null and is_instance_valid(_notifications_panel):
		return
	_notifications_toast_layer = Control.new()
	_notifications_toast_layer.name = "NotificationToasts"
	_notifications_toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notifications_toast_layer.z_index = 95
	add_child(_notifications_toast_layer)

	# The panel owns its own chrome, filters and sorting now; main keeps the
	# store (push, cap, dedup, badge). See notifications_panel.gd.
	_notifications_panel = NotificationsPanel.new()
	_notifications_panel.name = "NotificationsPanel"
	_notifications_panel.main_ref = self
	_notifications_panel.cleared.connect(_clear_notifications)
	add_child(_notifications_panel)
	_apply_panel_layout()
	# Resume the toast pump when typing focus leaves any field — not only
	# the keeper box (Settings / search used to stall critical toasts).
	var vp := get_viewport()
	if vp != null and not vp.gui_focus_changed.is_connected(_on_gui_focus_changed_toast_pump):
		vp.gui_focus_changed.connect(_on_gui_focus_changed_toast_pump)


func _on_gui_focus_changed_toast_pump(_control: Control) -> void:
	if _typing_focus_in_ui():
		return
	_pump_notification_toast_queue()


# Hand the store to the panel to render. Kept as a named function because
# several places (push, clear, mark-read) trigger a re-render.
func _refresh_notifications_panel_view() -> void:
	if _notifications_panel == null or not is_instance_valid(_notifications_panel):
		return
	_notifications_panel.refresh(_notifications)
	# COMMS #44 — while the centre is open, newly arrived visible rows are
	# already being looked at; mark them read so the badge does not lie.
	if _notifications_panel.visible:
		_mark_visible_notifications_read()


func _clear_notifications() -> void:
	_notifications.clear()
	if _sim != null:
		_notification_story_idx = (_sim.story_events as Array).size()
	else:
		_notification_story_idx = 0
	_refresh_notifications_panel_view()
	_update_notification_badge()


func _kind_icon(kind: String) -> String:
	return CommsInbox.kind_icon(kind)


func _on_milestone_earned(api_name: String, definition: Dictionary) -> void:
	var title: String = String(definition.get("title", ""))
	if title.is_empty():
		return
	_push_notification("milestone", NOTIF_SEVERITY_IMPORTANT, "Milestone — %s" % title,
			String(definition.get("desc", "")), true,
			{
				"group": String(definition.get("group", "")),
				"api_name": api_name,
			})


func _push_notification(kind: String, severity: String, title: String, body: String,
		show_toast: bool = false, meta: Dictionary = {}) -> void:
	var now: int = int(Time.get_unix_time_from_system())
	var notif: Dictionary = {
		"id": _notification_next_id,
		"ts": now,
		"kind": kind,
		"severity": severity,
		"title": title,
		"body": body,
		"meta": meta,
	}
	_notification_next_id += 1
	notif["read"] = false
	notif["repeat"] = 1
	# VISUAL_DIRECTIONS #19 — fold repeats into the row they repeat rather than
	# appending. The toast lane was already policed; the badge was not, which is
	# how it read 53 inside the first twenty seconds of a boot.
	CommsInbox.coalesce_into(_notifications, notif, now)
	if _notifications.size() > NOTIF_MAX_HISTORY:
		_notifications.pop_front()
	_update_notification_badge()
	# COMMS #121 — quiet mutes ambient toasts; history still records.
	var quiet: bool = _comms_quiet_active()
	var calm_cfg := _cfg()
	if calm_cfg != null and bool(calm_cfg.get("calm_mode")) \
			and severity != "important" and severity != "critical":
		show_toast = false
	if show_toast and _cinema_active \
			and severity != "important" and severity != "critical":
		show_toast = false
	if show_toast and not CommsInbox.allows_toast(kind, severity, quiet):
		show_toast = false
	if show_toast:
		# Keyed on TITLE, not body: two different sentences under one headline
		# ("Fish extirpated", "Shrimp colony collapsed" both under "Population
		# collapse") are one event to the player, and stacking them was the
		# visible half of #19. Critical gets a shorter window, not no window.
		var dedup_key: String = "%s|%s" % [kind, title]
		var now_unix: int = int(Time.get_unix_time_from_system())
		var dedup_window: int = CommsInbox.coalesce_window_for(severity)
		if _toast_recent_keys.has(dedup_key) \
				and now_unix - int(_toast_recent_keys[dedup_key]) < dedup_window:
			show_toast = false
		else:
			_toast_recent_keys[dedup_key] = now_unix
	if show_toast:
		# COMMS #1 — priority enqueue into the shared notif toast lane.
		CommsInbox.enqueue_toast(_notification_toast_queue, notif)
		_pump_notification_toast_queue()
	if _notifications_panel != null and _notifications_panel.visible:
		_refresh_notifications_panel_view()


func _pump_notification_toast_queue() -> void:
	if _notifications_toast_layer == null:
		return
	if _typing_focus_in_ui():
		return
	while _notification_toast_active < CommsInbox.TOAST_MAX_VISIBLE \
			and not _notification_toast_queue.is_empty():
		var notif: Dictionary = _notification_toast_queue.pop_front()
		_spawn_notification_toast(notif)


# Present one queued notification. Was 69 lines of hand-built PanelContainer,
# StyleBoxFlat and tween; now the shared Toast component (messaging pass) —
# which also gives it severity colour, click-to-dismiss, pause-on-hover, and
# a dwell that scales with how much there is to read.
func _spawn_notification_toast(notif: Dictionary) -> void:
	if _notifications_toast_layer == null:
		return
	_notification_toast_active += 1
	var kind: String = String(notif.get("kind", "system"))
	var severity: String = String(notif.get("severity", NOTIF_SEVERITY_INFO))
	var toast_meta: Dictionary = notif.get("meta", {})
	var subject_id: String = String(toast_meta.get("subject_id", ""))
	var focus_toast := Callable()
	if subject_id != "":
		focus_toast = _focus_toast_subject.bind(subject_id)
	elif bool(toast_meta.get("chronicle", false)):
		focus_toast = _open_chronicle_from_toast
	var toast_cfg: Dictionary = {
		"title": String(notif.get("title", "")),
		"body": String(notif.get("body", "")),
		"icon": _kind_icon(kind),
		"level": Toast.level_for_severity(severity, kind),
		"kind": kind,
		"focus": focus_toast,
	}
	var open_chronicle: bool = bool(toast_meta.get("chronicle", false))
	# VISUAL_TRUTH #433 — milestone toasts open the trophy room, unless this
	# toast is a Chronicle chapter-close (meta.chronicle) which should open L.
	if open_chronicle:
		toast_cfg["action_label"] = tr("Chronicle")
		toast_cfg["action"] = _open_chronicle_from_toast
	elif kind == "milestone":
		toast_cfg["action_label"] = tr("Trophies")
		# Toast._on_action opens then dismisses; attach_toast_deeplink sets
		# the shared Trophies label/tooltip on the same button.
		toast_cfg["action"] = _open_milestones_from_toast
	var t: Toast = ToastStack.present(_notifications_toast_layer, toast_cfg)
	if t == null:
		_notification_toast_active = maxi(0, _notification_toast_active - 1)
		return
	if kind == "milestone" and not open_chronicle and t.action_button() != null:
		MilestonesPanel.attach_toast_deeplink(
			t.action_button(), _open_milestones_from_toast)
	t.dismissed.connect(func(_x):
		_notification_toast_active = maxi(0, _notification_toast_active - 1)
		if _follow_thought_strip != null and _follow_thought_strip.visible:
			_layout_follow_thought_strip()
		_pump_notification_toast_queue())
	if _follow_thought_strip != null and _follow_thought_strip.visible:
		_layout_follow_thought_strip()


func _open_milestones_from_toast() -> void:
	_ensure_milestones_panel()
	if _milestones_panel != null and _milestones_panel.has_method("open_from_toast"):
		_milestones_panel.call("open_from_toast")
	else:
		open_milestones_panel()


func _collect_story_notifications() -> void:
	if _sim == null:
		return
	var events: Array = _sim.story_events
	if _notification_story_idx < 0:
		_notification_story_idx = 0
	if _notification_story_idx > events.size():
		_notification_story_idx = events.size()
	for i in range(_notification_story_idx, events.size()):
		var e: Dictionary = events[i]
		var text: String = String(e.get("text", ""))
		if text == "" or bool(e.get("skip_notification", false)):
			continue
		var info: Dictionary = _classify_story_notification(text)
		var story_meta: Dictionary = {}
		var story_subject: String = String(e.get("subject_id", ""))
		if story_subject != "":
			story_meta["subject_id"] = story_subject
		_push_notification(
			String(info.get("kind", "milestone")),
			String(info.get("severity", NOTIF_SEVERITY_INFO)),
			String(info.get("title", "Tank event")),
			text,
			bool(info.get("toast", false)),
			story_meta
		)
	_notification_story_idx = events.size()


func _focus_toast_subject(subject_id: String) -> void:
	var fish: Fish = _fish_by_id(subject_id)
	if fish != null and is_instance_valid(fish):
		follow_creature(fish, FollowMode.CINEMATIC)


func _open_chronicle_from_toast() -> void:
	if _chronicle_panel == null:
		var script := load("res://scripts/chronicle_panel.gd")
		_chronicle_panel = script.new() as Control
		_chronicle_panel.name = "ChroniclePanel"
		_chronicle_panel.set("main_ref", self)
		add_child(_chronicle_panel)
		_apply_panel_layout()
	if _chronicle_panel.has_method("jump_to_latest"):
		_chronicle_panel.call("jump_to_latest")
	if PanelTheme.is_panel_open(_chronicle_panel):
		if _chronicle_panel.has_method("refresh"):
			_chronicle_panel.refresh()
		return
	_toggle_chronicle_panel()


func _classify_story_notification(text: String) -> Dictionary:
	var low: String = text.to_lower()
	if low.contains("passed") or low.contains("death") or low.contains("died"):
		return {"kind": "death", "severity": NOTIF_SEVERITY_INFO, "title": "A life", "toast": true}
	if low.contains("hatch") or low.contains("born") or low.contains("fry") or low.contains("eggs laid"):
		return {"kind": "birth", "severity": NOTIF_SEVERITY_INFO, "title": "A birth", "toast": true}
	if low.begins_with("first "):
		return {"kind": "story", "severity": NOTIF_SEVERITY_INFO, "title": "A first", "toast": true}
	if low.contains("collapsed") or low.contains("extirpated") or low.contains("gone"):
		return {"kind": "population", "severity": NOTIF_SEVERITY_CRITICAL, "title": "Population collapse", "toast": true}
	if low.contains("swelling") or low.contains("population at"):
		return {"kind": "population", "severity": NOTIF_SEVERITY_IMPORTANT, "title": "Population shift", "toast": true}
	if low.contains("generation") or low.contains("lineages deepening") or low.contains("reached"):
		return {"kind": "milestone", "severity": NOTIF_SEVERITY_IMPORTANT, "title": "Milestone reached", "toast": true}
	if low.contains("bloom") or low.contains("walstad pulse"):
		return {"kind": "population", "severity": NOTIF_SEVERITY_INFO, "title": "Ecosystem update", "toast": false}
	return {"kind": "milestone", "severity": NOTIF_SEVERITY_INFO, "title": "Story event", "toast": false}


func _collect_water_alert_notifications() -> void:
	if _stats.is_empty():
		return
	var o2: float = float(_stats.get("dissolved_o2", 1.0))
	var ammonia: float = float(_stats.get("ammonia", 0.0))
	var nitrite: float = float(_stats.get("nitrite", 0.0))

	var o2_crit: bool = o2 < 0.42
	if o2_crit and not _water_alert_low_o2_active:
		_water_alert_low_o2_active = true
		_push_notification("water_alert", NOTIF_SEVERITY_CRITICAL,
			"Critical O2", "Dissolved oxygen dropped to %d%%." % int(round(o2 * 100.0)), true)
	elif not o2_crit and _water_alert_low_o2_active and o2 > 0.56:
		_water_alert_low_o2_active = false
		_push_notification("water_alert", NOTIF_SEVERITY_IMPORTANT,
			"O2 recovering", "Dissolved oxygen recovered to %d%%." % int(round(o2 * 100.0)), false)

	var ammonia_crit: bool = ammonia >= 0.35
	if ammonia_crit and not _water_alert_ammonia_active:
		_water_alert_ammonia_active = true
		_push_notification("water_alert", NOTIF_SEVERITY_CRITICAL,
			"Ammonia spike", "Ammonia reached %.2f ppm." % ammonia, true)
	elif not ammonia_crit and _water_alert_ammonia_active and ammonia < 0.22:
		_water_alert_ammonia_active = false
		_push_notification("water_alert", NOTIF_SEVERITY_IMPORTANT,
			"Ammonia easing", "Ammonia fell to %.2f ppm." % ammonia, false)

	var nitrite_crit: bool = nitrite >= 0.30
	if nitrite_crit and not _water_alert_nitrite_active:
		_water_alert_nitrite_active = true
		_push_notification("water_alert", NOTIF_SEVERITY_CRITICAL,
			"Nitrite spike", "Nitrite reached %.2f ppm." % nitrite, true)
	elif not nitrite_crit and _water_alert_nitrite_active and nitrite < 0.20:
		_water_alert_nitrite_active = false
		_push_notification("water_alert", NOTIF_SEVERITY_IMPORTANT,
			"Nitrite easing", "Nitrite fell to %.2f ppm." % nitrite, false)


# Story popup — scrollable list of milestone events from sim.story_events.
# Reuses the same chrome as the history popup but swaps the sparkline for
# a RichTextLabel showing one event per line, newest first.
var _story_popup: ChipPopup = null
var _story_list: RichTextLabel = null
var _story_title: Label = null
var _story_tab: String = "tank"
var _story_tab_tank_btn: Button = null
var _story_tab_guardian_btn: Button = null
var _story_copy_btn: Button = null
var _story_follow_row: HBoxContainer = null
var _guardian_consent_layer: Control = null
var _plant_inspector: PanelContainer = null
var _plant_inspector_body: Label = null
var _plant_health_chips: Array[ColorRect] = []
var _plant_hover: Plant = null
var _hover_name: Label = null
var _hover_name_id: int = 0
var _hover_name_dwell: float = 0.0
var _cursor_kind: String = ""
var _plant_hover_meter: Control = null
var _plant_hover_bar: ProgressBar = null


func _ensure_story_popup() -> void:
	if _story_popup != null and is_instance_valid(_story_popup):
		return
	_story_popup = ChipPopup.create(tr("Tank story"),
		PanelTheme.HUD_BORDER, _close_chip_popups)
	_story_popup.custom_minimum_size = Vector2(400, 248)
	var vbox: VBoxContainer = _story_popup.body
	vbox.add_theme_constant_override("separation", 8)
	_story_title = _story_popup.title_label

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	vbox.add_child(tab_row)
	_story_tab_tank_btn = Button.new()
	_story_tab_tank_btn.text = tr("Story")
	_story_tab_tank_btn.pressed.connect(func() -> void:
		_story_tab = "tank"
		_refresh_story_popup_body())
	tab_row.add_child(_story_tab_tank_btn)
	_story_tab_guardian_btn = Button.new()
	_story_tab_guardian_btn.text = tr("Guardian")
	_story_tab_guardian_btn.pressed.connect(func() -> void:
		_story_tab = "guardian"
		_refresh_story_popup_body())
	tab_row.add_child(_story_tab_guardian_btn)
	var tab_spacer := Control.new()
	tab_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(tab_spacer)
	_story_copy_btn = PanelTheme.make_icon_button("⧉")
	_story_copy_btn.tooltip_text = tr("Copy diary")
	_story_copy_btn.custom_minimum_size = Vector2(28, 28)
	_story_copy_btn.pressed.connect(_export_guardian_journal)
	tab_row.add_child(_story_copy_btn)

	_story_follow_row = HBoxContainer.new()
	vbox.add_child(_story_follow_row)
	var follow_btn := PanelTheme.make_ghost_button("Find guardian in tank →")
	follow_btn.pressed.connect(_follow_guardian_from_story)
	_story_follow_row.add_child(follow_btn)

	_story_list = RichTextLabel.new()
	_story_list.bbcode_enabled = true
	_story_list.fit_content = false
	_story_list.scroll_active = true
	_story_list.scroll_following = false
	_story_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_story_list.custom_minimum_size = Vector2(376, 168)
	_story_list.add_theme_color_override("default_color", Color(0.86, 0.90, 0.96, 0.95))
	# The tank's narrative voice → Serif.
	PanelTheme.apply_font(_story_list, PanelTheme.FONT_SERIF, PanelTheme.SIZE_BODY)
	vbox.add_child(_story_list)

	add_child(_story_popup)


func _show_story_popup(_chip_color: Color) -> void:
	_ensure_story_popup()
	if _sim == null:
		return
	_story_tab = "tank"
	_refresh_story_popup_body()
	_story_popup.size = _story_popup.custom_minimum_size
	_position_chip_popup(_story_popup, "mood")
	_story_popup.visible = true
	_chip_popup_key = "mood"


func _refresh_story_popup_body() -> void:
	if _sim == null or _story_list == null:
		return
	if _story_tab == "guardian":
		if _story_title != null:
			_story_title.text = tr("Guardian diary")
		var journal: Array = _sim.get_guardian_journal() if _sim.has_method("get_guardian_journal") else []
		_story_list.text = GuardianJournal.format_bbcode(journal)
	else:
		if _story_title != null:
			_story_title.text = tr("Tank story")
		var events: Array = _sim.story_events
		if events.is_empty():
			_story_list.text = "[color=#9aa8c8]%s[/color]" % tr("No story yet. Wait for things to happen.")
		else:
			var lines: Array[String] = []
			for i in range(events.size() - 1, -1, -1):
				var e: Dictionary = events[i]
				var t: float = float(e.get("t", 0.0))
				lines.append("[color=#9aa8c8]%s[/color]  %s" % [
					_format_story_t(t, e), String(e.get("text", "")),
				])
			_story_list.text = "\n".join(lines)
	_sync_story_tab_chrome()


func _sync_story_tab_chrome() -> void:
	if _story_tab_tank_btn != null:
		PanelTheme.style_compact_tool_button(_story_tab_tank_btn, _story_tab == "tank")
	if _story_tab_guardian_btn != null:
		PanelTheme.style_compact_tool_button(_story_tab_guardian_btn, _story_tab == "guardian")
	if _story_copy_btn != null:
		_story_copy_btn.visible = _story_tab == "guardian"
	if _story_follow_row != null:
		_story_follow_row.visible = _story_tab == "guardian"


func _follow_guardian_from_story() -> void:
	if _sim == null or not _sim.has_method("_find_guardian_fish"):
		return
	var g: Fish = _sim._find_guardian_fish()
	if g == null:
		_push_notification("guardian", "info", "No guardian", "The guardian hasn't arrived yet.", false)
		return
	_assign_creature_target(g)
	_close_chip_popups()


func _export_guardian_journal() -> void:
	if _sim == null or not _sim.has_method("export_guardian_journal_plain"):
		return
	DisplayServer.clipboard_set(_sim.export_guardian_journal_plain())
	if has_method("push_notification"):
		_push_notification("guardian", "info", "Diary copied", "Guardian journal copied to clipboard.", false)


func _try_pick_plant_at(screen_pos: Vector2) -> void:
	if _sim == null or camera == null:
		return
	var picked: Plant = _ray_pick_plant(screen_pos)
	if picked == null:
		if _plant_inspector != null:
			_plant_inspector.visible = false
		return
	_show_plant_inspector(picked)


func _ray_pick_plant(screen_pos: Vector2) -> Plant:
	var sv_pos: Vector2 = _window_mouse_to_viewport(screen_pos)
	var ro: Vector3 = camera.project_ray_origin(sv_pos)
	var rd: Vector3 = camera.project_ray_normal(sv_pos)
	var best: Plant = null
	var best_d2: float = 2.25
	for p in _sim.plants:
		if not is_instance_valid(p):
			continue
		var pt: Vector3 = p.global_position + Vector3(0, p.top_world_y() * 0.45, 0)
		var t: float = clampf((pt - ro).dot(rd), 0.0, 120.0)
		var closest: Vector3 = ro + rd * t
		var d2: float = closest.distance_squared_to(pt)
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


func _ensure_plant_inspector() -> void:
	if _plant_inspector != null and is_instance_valid(_plant_inspector):
		return
	_plant_inspector = PanelTheme.panel_card("")
	_plant_inspector.visible = false
	_plant_inspector.mouse_filter = Control.MOUSE_FILTER_STOP
	_plant_inspector.custom_minimum_size = Vector2(320, 120)
	var vbox := PanelTheme.panel_card_body(_plant_inspector)
	_plant_inspector_body = Label.new()
	_plant_inspector_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plant_inspector_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PanelTheme.apply_font(_plant_inspector_body, PanelTheme.FONT_SANS, PanelTheme.SIZE_BODY)
	vbox.add_child(_plant_inspector_body)
	var key := HBoxContainer.new()
	key.add_theme_constant_override("separation", 6)
	var key_label := Label.new()
	key_label.text = tr("Health")
	PanelTheme.apply_font(key_label, PanelTheme.FONT_SANS, PanelTheme.SIZE_CAPTION)
	key.add_child(key_label)
	var bands: Array[Color] = [
		Color(0.45, 0.32, 0.16), Color(0.55, 0.62, 0.28), Color(0.28, 0.62, 0.34),
	]
	for band_col in bands:
		var chip := ColorRect.new()
		chip.custom_minimum_size = Vector2(16, 12)
		chip.color = band_col
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key.add_child(chip)
		_plant_health_chips.append(chip)
	vbox.add_child(key)
	add_child(_plant_inspector)


func _show_plant_inspector(plant: Plant) -> void:
	_ensure_plant_inspector()
	if not plant.has_method("get_growth_inspector"):
		return
	var info: Dictionary = plant.get_growth_inspector()
	var diag: Dictionary = info.get("diag", {})
	var lines: PackedStringArray = []
	lines.append(String(info.get("species", "Plant")))
	lines.append("Health %d%% · growth to next voxel %d%%" % [
		int(round(float(info.get("health", 0.0)) * 100.0)),
		int(round(float(info.get("growth_pct", 0.0)))),
	])
	lines.append("Limiting: %s" % String(info.get("limiting_text", "balanced")))
	if not diag.is_empty():
		lines.append("%.1fs/vox · rate %.3f · softmin %.0f%%" % [
			float(diag.get("seconds_per_voxel", 0.0)),
			float(diag.get("effective_rate", 0.0)),
			float(diag.get("softmin_core", 0.0)) * 100.0,
		])
		lines.append("N %.0f%% · L %.0f%% · eti %.0f%% · CO₂ %.0f%% · starch %.0f%% · succ %.0f%%" % [
			float(diag.get("f_nutrient", diag.get("nutrient_mult", 0.0))) * 100.0,
			float(diag.get("lim_light", diag.get("f_light", 0.0))) * 100.0,
			float(diag.get("f_etiolation", 0.0)) * 100.0,
			float(diag.get("lim_co2", diag.get("f_co2", 0.0))) * 100.0,
			float(diag.get("f_starch", 0.0)) * 100.0,
			float(diag.get("succession_mult", 1.0)) * 100.0,
		])
	_plant_inspector_body.text = "\n".join(lines)
	var health_now: float = float(info.get("health", 0.0))
	var health_band: int = 0 if health_now < 0.4 else (1 if health_now < 0.75 else 2)
	for chip_i in _plant_health_chips.size():
		_plant_health_chips[chip_i].modulate = Color(1, 1, 1, 1) if chip_i == health_band else Color(1, 1, 1, 0.35)
	var anchor: Vector3 = plant.global_position + Vector3(0, plant.top_world_y() + 0.35, 0)
	var screen: Vector2 = _subviewport_to_root_ui(camera.unproject_position(anchor))
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var panel_sz: Vector2 = _plant_inspector.custom_minimum_size
	_plant_inspector.position = Vector2(
		clampf(screen.x - panel_sz.x * 0.5, 8.0, vp.x - panel_sz.x - 8.0),
		clampf(screen.y - panel_sz.y - 14.0, 8.0, vp.y - panel_sz.y - 8.0),
	)
	_plant_inspector.visible = true


func _ensure_plant_hover_meter() -> void:
	if _plant_hover_meter != null and is_instance_valid(_plant_hover_meter):
		return
	_plant_hover_meter = Control.new()
	_plant_hover_meter.visible = false
	_plant_hover_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plant_hover_meter.custom_minimum_size = Vector2(64, 10)
	add_child(_plant_hover_meter)
	_plant_hover_bar = ProgressBar.new()
	_plant_hover_bar.show_percentage = false
	_plant_hover_bar.custom_minimum_size = Vector2(64, 8)
	_plant_hover_bar.max_value = 100.0
	var bg := PanelTheme.flat_box()
	bg.bg_color = Color(0.08, 0.12, 0.10, 0.55)
	bg.set_corner_radius_all(3)
	_plant_hover_bar.add_theme_stylebox_override("background", bg)
	var fill := PanelTheme.flat_box()
	fill.bg_color = Color(0.45, 0.92, 0.62, 0.92)
	fill.set_corner_radius_all(3)
	_plant_hover_bar.add_theme_stylebox_override("fill", fill)
	_plant_hover_meter.add_child(_plant_hover_bar)


func _update_plant_hover_meter() -> void:
	if _sim == null or camera == null or _aquascape.is_active or _orbiting \
			or _is_touch_active():
		if _plant_hover_meter != null:
			_plant_hover_meter.visible = false
		_plant_hover = null
		return
	var mouse_moved: bool = _last_mouse.distance_squared_to(_hover_pick_mouse) > 2.25
	var picked: Plant = _plant_hover if (_plant_hover != null and is_instance_valid(_plant_hover)) else null
	if mouse_moved or _hover_pick_t <= 0.0:
		picked = _ray_pick_plant(_last_mouse)
	if picked == null:
		if _plant_hover_meter != null:
			_plant_hover_meter.visible = false
		_plant_hover = null
		return
	_plant_hover = picked
	_ensure_plant_hover_meter()
	var pct: float = 0.0
	if picked.has_method("get_growth_inspector"):
		pct = float(picked.get_growth_inspector().get("growth_pct", 0.0))
	_plant_hover_bar.value = pct
	var anchor: Vector3 = picked.global_position + Vector3(0, picked.top_world_y() + 0.25, 0)
	var screen: Vector2 = _subviewport_to_root_ui(camera.unproject_position(anchor))
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if screen.x < -40.0 or screen.y < -40.0 or screen.x > vp.x + 40.0 or screen.y > vp.y + 40.0:
		_plant_hover_meter.visible = false
		return
	_plant_hover_meter.position = screen + Vector2(-32.0, -18.0)
	_plant_hover_meter.modulate.a = lerpf(_plant_hover_meter.modulate.a, 1.0, 0.18)
	_plant_hover_meter.visible = true


func _tick_hover_name(dt: float) -> void:
	if _photo_framing or _aquascape.is_active or _is_touch_active():
		_clear_hover_name()
		_hover_creature_cached = null
		return
	var mpos: Vector2 = get_viewport().get_mouse_position()
	var mouse_moved: bool = mpos.distance_squared_to(_hover_pick_mouse) > 2.25
	_hover_pick_t -= dt
	if mouse_moved or _hover_pick_t <= 0.0:
		_hover_pick_mouse = mpos
		_hover_pick_t = 0.066  # ~15 Hz hover pick refresh
		_hover_creature_cached = _pick_creature_at_click(mpos)
	var subject: Node = _hover_creature_cached if is_instance_valid(_hover_creature_cached) else null
	if subject == null and _plant_hover != null and is_instance_valid(_plant_hover):
		subject = _plant_hover
	var sid: int = 0 if subject == null else subject.get_instance_id()
	if sid != _hover_name_id:
		_hover_name_id = sid
		_hover_name_dwell = 0.0
		if _hover_name != null:
			_hover_name.visible = false
		return
	if subject == null or not is_instance_valid(subject):
		return
	_hover_name_dwell += dt
	if _hover_name_dwell < 0.4:
		return
	_ensure_hover_name()
	_hover_name.text = _hover_caption(subject)
	var anchor: Vector3 = subject.global_position if subject is Node3D else Vector3.ZERO
	if subject is Plant:
		anchor += Vector3(0, (subject as Plant).top_world_y() + 0.35, 0)
	elif subject is Node3D:
		anchor += Vector3(0, 0.35, 0)
	if camera == null:
		return
	var screen: Vector2 = _subviewport_to_root_ui(camera.unproject_position(anchor))
	_hover_name.position = screen + Vector2(10.0, -18.0)
	_hover_name.visible = true


func _clear_hover_name() -> void:
	_hover_name_id = 0
	_hover_name_dwell = 0.0
	if _hover_name != null:
		_hover_name.visible = false


func _ensure_hover_name() -> void:
	if _hover_name != null and is_instance_valid(_hover_name):
		return
	_hover_name = Label.new()
	_hover_name.name = "HoverName"
	_hover_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	PanelTheme.style_hover_name_label(_hover_name)
	add_child(_hover_name)


func _hover_caption(node: Node) -> String:
	var caption: String = ""
	if node is Plant:
		var species_name: String = String(node.get("species_id")).replace("_", " ")
		caption = species_name if species_name != "" else "Plant"
	else:
		caption = _creature_display_name(node)
	var marks: String = _hover_status_marks(node)
	if marks != "":
		caption = "%s  %s" % [caption, marks]
	return caption


func _hover_status_marks(node: Node) -> String:
	if not node is Fish:
		return ""
	var marks: PackedStringArray = PackedStringArray()
	if float(node.get("hunger")) >= 0.65:
		marks.append("○")
	if bool(node.get("_asleep")):
		marks.append("☾")
	if float(node.get("court_timer")) > 0.4:
		marks.append("♥")
	if bool(node.get("_sick_sheen")):
		marks.append("+")
	return " ".join(marks)


# System cursor shapes over the tank: a grab hand while dragging the view and a
# pointing hand over a creature that can be clicked. The Display ignores the
# mouse, so the viewport's default shape is the one that shows.
func _sync_tool_cursor() -> void:
	if _cinema_active and _hud_idle_seconds > CINEMA_CURSOR_IDLE_S:
		_cursor_kind = ""
		return
	var kind: String = _tool_cursor_kind()
	if kind == _cursor_kind:
		return
	_cursor_kind = kind
	match kind:
		"drag":
			Input.set_default_cursor_shape(Input.CURSOR_DRAG)
		"point":
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		"cross":
			Input.set_default_cursor_shape(Input.CURSOR_CROSS)
		_:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _tool_cursor_kind() -> String:
	if _drag_mode == "sprinkle":
		return "point"
	if _drag_mode != "" and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
		return "drag"
	if Input.is_key_pressed(KEY_SPACE) and not _typing_focus_in_ui():
		return "drag"
	if _aquascape.is_active:
		if _aquascape.tool == "select":
			var mp: Vector2 = get_viewport().get_mouse_position()
			if not _click_hits_interactive_hud(mp) and _aquascape.hovering_pickable(mp):
				return "point"
		elif _aquascape.tool in ["object", "block", "line", "box", "fill", "grad", "eyedropper", "paste"]:
			var mp2: Vector2 = get_viewport().get_mouse_position()
			if not _click_hits_interactive_hud(mp2):
				return "cross"
		return "arrow"
	if _hover_name_id != 0:
		return "point"
	return "arrow"


var _water_popup: ChipPopup = null
var _water_detail: Label = null
var _alert_popup: ChipPopup = null
var _alert_detail: Label = null


func _ensure_water_popup() -> void:
	if _water_popup != null and is_instance_valid(_water_popup):
		return
	_water_popup = ChipPopup.create(tr("Water chemistry"),
		Color8(127, 183, 216), _close_chip_popups)
	_water_detail = _water_popup.add_detail_label()
	add_child(_water_popup)


func _show_water_chemistry_popup(_chip_color: Color) -> void:
	_ensure_water_popup()
	_water_popup.show_lines(OnboardingLegibility.water_detail_lines(_stats), 248.0)
	_position_chip_popup(_water_popup, "water")
	_water_popup.visible = true
	_chip_popup_key = "water"


var _alert_care_btn: Button = null


func _ensure_alert_popup() -> void:
	if _alert_popup != null and is_instance_valid(_alert_popup):
		return
	_alert_popup = ChipPopup.create(tr("Tank alert"),
		Color8(224, 176, 96), _close_chip_popups)
	_alert_detail = _alert_popup.add_detail_label()
	# Wish #258 — deep-link into Care so guidance can become action.
	var care_row := HBoxContainer.new()
	care_row.alignment = BoxContainer.ALIGNMENT_END
	care_row.add_theme_constant_override("separation", 8)
	_alert_popup.body.add_child(care_row)
	_alert_care_btn = PanelTheme.make_primary_button(tr("Open Care"))
	_alert_care_btn.pressed.connect(_on_alert_open_care)
	care_row.add_child(_alert_care_btn)
	add_child(_alert_popup)


func _on_alert_open_care() -> void:
	_close_chip_popups()
	var kind: String = _current_alert_kind()
	match kind:
		"waste", "ammonia", "nitrite", "algae", "low_o2":
			# Low O₂ wants a water change / surface exchange, not a filter rinse.
			_on_care_water_pressed()
		"bleach":
			_on_care_filter_pressed()
		_:
			_on_care_water_pressed()
	if _care_dock != null:
		_care_dock.visible = true
		_pulse_care_dock()


func _current_alert_kind() -> String:
	var o2_pct: int = int(round(float(_stats.get("dissolved_o2", 0.0)) * 100.0))
	var algae: int = int(_stats.get("algae_clusters", 0))
	var waste: int = int(_stats.get("waste_particles", 0))
	if o2_pct < 42:
		return "low_o2"
	if algae > 20:
		return "algae"
	if waste > 30:
		return "waste"
	if float(_stats.get("nitrite", 0.0)) >= 0.30:
		return "nitrite"
	if float(_stats.get("ammonia", 0.0)) >= 0.35:
		return "ammonia"
	if float(_stats.get("reef_bleach_level", 0.0)) >= 0.35:
		return "bleach"
	return "none"


func _show_alert_guidance_popup(_chip_color: Color) -> void:
	var kind: String = _current_alert_kind()
	if kind == "none":
		_show_water_chemistry_popup(_chip_color)
		return
	_ensure_alert_popup()
	var accent: Color = Color8(224, 112, 112) if kind == "low_o2" else Color8(224, 176, 96)
	_alert_popup.add_theme_stylebox_override("panel", ChipPopup.stylebox(accent))
	var lines: PackedStringArray = OnboardingLegibility.alert_guidance(kind, _stats)
	_alert_detail.text = "\n".join(lines)
	if kind in ["bleach", "ammonia", "nitrite", "low_o2"]:
		lines.append("")
		lines.append("— Chemistry —")
		for wl in OnboardingLegibility.water_detail_lines(_stats):
			lines.append(wl)
		_alert_detail.text = "\n".join(lines)
	# Extra room for the Care deep-link row under the guidance text.
	_alert_popup.custom_minimum_size = _chip_popup_size_for_lines(lines.size() + 2, 280.0)
	_alert_popup.size = _alert_popup.custom_minimum_size
	_position_chip_popup(_alert_popup, "alert")
	_alert_popup.visible = true
	_chip_popup_key = "alert"


# Render an elapsed sim-time into a short "Xm" / "Xh Ym" string for the
# left margin of each story line. Keeps the diary scannable rather than
# raw-second timestamped.
func _format_story_t(t: float, ev: Dictionary = {}) -> String:
	if ev.has("sim_day") and String(ev.get("sim_day", "")) != "":
		return String(ev.get("sim_day"))
	var s: int = int(t)
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm" % int(s / 60.0)
	var h: int = int(s / 3600.0)
	var m: int = int((s % 3600) / 60.0)
	return "%dh %dm" % [h, m]


# History popup. Single instance — reused across taps. Opens centered
# under the StatsBar with the sparkline + min / max / current labels.
var _history_popup: ChipPopup = null
var _history_sparkline: Control = null
var _history_title: Label = null
var _history_stats: Label = null


func _ensure_history_popup() -> void:
	if _history_popup != null and is_instance_valid(_history_popup):
		return
	_history_popup = ChipPopup.create(tr("Population"),
		PanelTheme.HUD_BORDER, _close_chip_popups)
	var vbox: VBoxContainer = _history_popup.body
	_history_title = _history_popup.title_label

	_history_stats = Label.new()
	_history_stats.add_theme_font_size_override("font_size", 10)
	_history_stats.add_theme_color_override("font_color", Color(0.72, 0.78, 0.85, 0.85))
	vbox.add_child(_history_stats)

	_history_sparkline = _make_sparkline()
	vbox.add_child(_history_sparkline)

	add_child(_history_popup)


# Build a Control whose _draw paints the polyline over a soft fill region.
# Stores its data in metadata so we don't need a custom class file.
func _make_sparkline() -> Control:
	var c := Control.new()
	c.set_meta("samples", [])
	c.set_meta("color", Color.WHITE)
	# Use a script-on-the-fly via a connected _draw lambda. Godot 4 supports
	# the `draw` signal that fires when a Control redraws, which lets us
	# paint without a separate .gd file.
	c.draw.connect(_draw_sparkline_on.bind(c))
	return c


func _draw_sparkline_on(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	_draw_sparkline(c)


func _draw_sparkline(c: Control) -> void:
	var samples: Array = c.get_meta("samples", [])
	if samples.size() < 2:
		return
	var color: Color = c.get_meta("color", Color.WHITE)
	var max_v: float = -INF
	var min_v: float = INF
	for v in samples:
		var fv: float = float(v)
		if fv > max_v:
			max_v = fv
		if fv < min_v:
			min_v = fv
	var rng: float = max_v - min_v
	if rng < 0.001:
		rng = 1.0
	var sz: Vector2 = c.size
	var dx: float = sz.x / float(samples.size() - 1)
	var pts := PackedVector2Array()
	for i in samples.size():
		var v: float = float(samples[i])
		var y: float = sz.y - ((v - min_v) / rng) * sz.y
		pts.append(Vector2(i * dx, y))
	# Soft fill under the line for legibility against the dark backdrop.
	var fill := pts.duplicate()
	fill.append(Vector2(sz.x, sz.y))
	fill.append(Vector2(0, sz.y))
	var fill_color := color
	fill_color.a = 0.18
	c.draw_colored_polygon(fill, fill_color)
	c.draw_polyline(pts, color, 1.6, true)


func _show_history_popup(hist_key: String, chip_key: String, color: Color) -> void:
	_ensure_history_popup()
	if _sim == null:
		return
	var hist: Array = _sim.population_history.get(hist_key, [])
	if hist.is_empty():
		# Single placeholder so the popup isn't empty on a fresh tank.
		hist = [0, 0]
	# Title + min/max/current line. We keep the units implicit (the chip's
	# icon already conveys "fish" / "plants" / etc.) so the number itself
	# is the focus.
	var title := chip_key.capitalize()
	_history_title.text = title + " — last %d s" % hist.size()
	var cur: float = float(hist[-1])
	var lo: float = float(hist[0])
	var hi: float = float(hist[0])
	for v in hist:
		var fv: float = float(v)
		if fv < lo:
			lo = fv
		if fv > hi:
			hi = fv
	_history_stats.text = tr("now %s   min %s   max %s") % [
		_fmt_history(cur), _fmt_history(lo), _fmt_history(hi),
	]
	var band: Vector2 = OnboardingLegibility.history_healthy_band(hist_key)
	if band.y > 0.0:
		_history_stats.text += "   healthy %.0f–%.0f%%" % [band.x * 100.0, band.y * 100.0]
	_history_sparkline.set_meta("samples", hist.duplicate())
	_history_sparkline.set_meta("color", color)
	_history_sparkline.queue_redraw()
	var dims: Vector2 = _history_popup_dimensions(hist_key)
	_history_popup.custom_minimum_size = dims
	_history_popup.size = dims
	_history_sparkline.custom_minimum_size = Vector2(
		maxf(180.0, dims.x - 28.0), maxf(32.0, dims.y - 42.0))
	_history_popup.add_theme_stylebox_override("panel", _chip_popup_stylebox(color))
	_position_chip_popup(_history_popup, chip_key)
	_history_popup.visible = true
	_chip_popup_key = chip_key


# Tight number formatter: integers as-is, fractions to 2 decimals.
# Keeps the "now 1.00   min 0.85   max 1.00" row readable for the
# dissolved_o2 chip which is in [0, 1] while still showing "now 12"
# for integer-valued fish counts.
func _fmt_history(v: float) -> String:
	if absf(v - round(v)) < 0.005:
		return str(int(round(v)))
	return "%.2f" % v


# Mirror MobileHUD's idle-dim for the top HUD. Resets the timer; called from
# every input handler. Restores full brightness if we were dimmed.
func _minimal_hud_hidden() -> bool:
	var cfg := _cfg()
	if cfg == null or not bool(cfg.get("minimal_hud")):
		return false
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var pointer: Vector2 = get_viewport().get_mouse_position()
	var edge: float = 36.0
	var near_edge: bool = pointer.x <= edge or pointer.y <= edge \
			or pointer.x >= vp.x - edge or pointer.y >= vp.y - edge
	return not near_edge


func _idle_reveal_allowed() -> bool:
	if _immersive_mode or _photo_framing:
		return false
	if _aquascape != null and _aquascape.is_active:
		return false
	if _ui_panels != null and _ui_panels.is_any_panel_open():
		return false
	if _gamepad_menu != null and is_instance_valid(_gamepad_menu):
		return false
	return true


func _notify_hud_input() -> void:
	_hud_idle_seconds = 0.0
	_sync_cinema_cursor()
	# Each interaction restarts the cinema-tour dwell so it advances only after
	# you've stopped fiddling.
	_cinema_accum = 0.0
	# A real interaction ends the idle "screensaver" tour (but not one you
	# started yourself with the Cinema button).
	if _cinema_auto and _cinema_active:
		set_cinema_mode(false)
	if _minimal_hud_hidden():
		return
	if top_hud != null and top_hud.modulate != HUD_LIT_MODULATE:
		top_hud.modulate = HUD_LIT_MODULATE
	if right_rail != null and right_rail.modulate != HUD_LIT_MODULATE:
		right_rail.modulate = HUD_LIT_MODULATE
	if footer_bar != null and footer_bar.modulate != HUD_LIT_MODULATE:
		footer_bar.modulate = HUD_LIT_MODULATE


# Format "{total} / {adults}{a_suf} {kids}{k_suf}" with the breakdown hidden
# if the population is zero or undifferentiated. Examples:
#   fish 0       -> "0" dim
#   fish 6       -> "6"            (no babies, no adults stat available)
#   fish 4 ad/2f -> "4 / 2A 2F"
func _pop_str(total: int, adults: int, kids: int, a_suf: String, k_suf: String) -> String:
	if total == 0:
		return "[color=#777777]0[/color]"
	if adults == 0 and kids == 0:
		return "%d" % total
	return "%d / %d%s %d%s" % [total, adults, a_suf, kids, k_suf]


func _day_label(p: float) -> String:
	# Map day_phase (0=dawn, 0.25=midday, 0.5=dusk, 0.75=midnight) to a label.
	if p < 0.125: return tr("dawn")
	elif p < 0.375: return tr("day")
	elif p < 0.5: return tr("dusk")
	elif p < 0.875: return tr("night")
	else: return tr("dawn")


func _is_night_time() -> bool:
	if not is_instance_valid(_sim):
		return false
	var p: float = fposmod(float(_sim.day_phase), 1.0)
	return p >= 0.5 and p < 0.875


func _add_tank_lights_toggle() -> void:
	# Always-visible Light rail button. Click opens _light_panel where the
	# tank-lights toggle, intensity, warmth, and caustics live together.
	if _rail_vbox == null:
		return
	_light_btn = Button.new()
	_light_btn.name = "LightToggle"
	_light_btn.focus_mode = Control.FOCUS_NONE
	_light_btn.pressed.connect(_toggle_light_panel)
	_rail_vbox.add_child(_light_btn)
	# Slot between Notifications and the RailDivider so it groups with the
	# transient alert-style toggles, not the settings cluster below.
	var notif_idx: int = notifications_toggle.get_index() if notifications_toggle != null else -1
	if notif_idx >= 0:
		_rail_vbox.move_child(_light_btn, notif_idx + 1)
	UiIcons.apply_rail_button(_light_btn, "light", _is_mobile())
	PanelTheme.style_rail_button(_light_btn, false)


func _toggle_light_panel() -> void:
	_ui_toggle_side(UiPanelManager.SIDE_LIGHT)


func _ensure_light_panel() -> void:
	if is_instance_valid(_light_panel):
		return
	_light_day_phase_dragging = false
	# REFINEMENT_II #70 — block preset→custom flips while wiring controls.
	_light_applying_preset = true
	_light_panel = PanelContainer.new()
	_light_panel.name = "LightPanel"
	_light_panel.visible = false
	_light_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_light_panel.custom_minimum_size = Vector2(PanelTheme.PANEL_MIN_W, 0)
	PanelTheme.apply_panel_chrome(_light_panel)
	add_child(_light_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	_light_panel.add_child(outer)

	# House header: title + × (the panel has no actions, so no footer).
	outer.add_child(PanelTheme.make_panel_header(tr("Light"), func() -> void:
		_close_light_panel()
		_sync_rail_toggles()))
	outer.add_child(PanelTheme.make_rule())

	# Preset row: dropdown at the top so users can grab a curated look in
	# one click. Selecting a non-custom preset applies its values; touching
	# any slider/checkbox snaps back to "custom" (via _light_applying_preset
	# guard).
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	outer.add_child(preset_row)
	var preset_lbl := Label.new()
	preset_lbl.text = tr("Preset")
	preset_lbl.custom_minimum_size = Vector2(72, 0)
	preset_row.add_child(preset_lbl)
	_light_preset_option = OptionButton.new()
	_light_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_light_preset_option.fit_to_longest_item = false
	_light_preset_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_light_preset_option.add_item(tr("Custom"))
	_light_preset_option.set_item_metadata(0, "custom")
	for key in TankConfig.LIGHTING_PRESETS.keys():
		var preset: Dictionary = TankConfig.LIGHTING_PRESETS[key]
		_light_preset_option.add_item(tr(String(preset.get("label", key))))
		_light_preset_option.set_item_metadata(_light_preset_option.item_count - 1, key)
	_light_preset_option.item_selected.connect(_on_lighting_preset_selected)
	_light_preset_option.tooltip_text = tr("Hold \\ to compare with the lighting from before your latest edits.")
	preset_row.add_child(_light_preset_option)
	# Randomize button — picks a preset at random and jitters the values
	# so successive presses still give variety.
	var random_btn: Button = preload("res://scripts/dice_button.gd").new()
	random_btn.tooltip_text = tr("Randomize lighting (picks a preset and jitters its values)")
	random_btn.pressed.connect(func() -> void:
		random_btn.call("roll_face")
		_on_lighting_randomize_pressed())
	preset_row.add_child(random_btn)

	# Scroll body — every section gets added to `vbox` inside the scroll.
	# ScrollContainer's natural vertical size is 0; without a min height
	# it collapses to a single pixel and the user sees only the preset row.
	# Give it a generous height that _position_light_panel can re-clamp once
	# the viewport size is known.
	var scroll := ScrollContainer.new()
	scroll.name = "LightControlsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# No height floor: the panel is placed into RIGHT_COLUMN and the scroll
	# fills what is left (a 560 px floor ran the panel into the footer).
	outer.add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)
	# Stash so _position_light_panel can resize it to fit the viewport.

	_build_light_global_section(vbox)
	_build_light_fixture_section(vbox)
	_build_light_accent_section(vbox)
	_build_light_postprocess_section(vbox)
	_build_light_tod_section(vbox)

	var hint := PanelTheme.make_description()
	hint.text = tr("The aquarium lamp and daylight are separate. Drag the lamp or its pool in the tank to aim it; fixture shape is in Settings.")
	vbox.add_child(hint)
	PanelTheme.arm_explore_sections(outer)
	PanelTheme.fit_panel_content(_light_panel)
	_pull_light_panel_values()


# 2D pad widget for the sun direction. The X axis maps to cfg.light_yaw
# (0..1, full circle) and Y axis to cfg.light_pitch (0 top-down → 1 horizontal).
# Drawing draws a faint axis cross + a marker at the current value.
# Default values for every Light-panel control. Keyed by TankConfig var name
# so _attach_reset can look up "what does ↻ on this slider mean?" Defaults
# here MUST stay in sync with TankConfig.reset_to_defaults().

func _build_light_global_section(vbox: VBoxContainer) -> void:
	# ---- Global section ----
	_add_light_section(vbox, tr("Global"))

	_light_master_check = CheckBox.new()
	_light_master_check.text = tr("Lights enabled (master)")
	_light_master_check.set_meta("explore_skip", true)
	_light_master_check.toggled.connect(_on_light_master_toggled)
	vbox.add_child(_light_master_check)
	_attach_reset(_light_master_check, "light_master_enabled")

	_light_day_cycle_check = CheckBox.new()
	_light_day_cycle_check.text = tr("Day / night cycle running")
	_light_day_cycle_check.toggled.connect(_on_day_cycle_toggled)
	vbox.add_child(_light_day_cycle_check)
	_attach_reset(_light_day_cycle_check, "day_cycle_enabled")
	var clock_day := CheckBox.new()
	clock_day.text = tr("Follow the clock")
	clock_day.tooltip_text = tr("The tank's day matches the time on this machine. The cycle slider pauses while this is on.")
	clock_day.toggled.connect(func(v: bool) -> void:
		var cfg_clock := _cfg()
		if cfg_clock != null:
			cfg_clock.set("day_follows_clock", v)
			if cfg_clock.has_method("save_to_disk"):
				cfg_clock.save_to_disk())
	var cfg_now := _cfg()
	clock_day.button_pressed = cfg_now != null and bool(cfg_now.get("day_follows_clock"))
	vbox.add_child(clock_day)
	_attach_reset(clock_day, "day_follows_clock")

	_light_day_phase_value = Label.new()
	_light_day_phase_slider = PanelTheme.add_slider_row(
		vbox, tr("Time of day"), 0.0, 1.0, 0.01,
		_light_day_phase_value)
	_light_day_phase_slider.value_changed.connect(_on_day_phase_changed)
	_light_day_phase_slider.drag_started.connect(func() -> void:
		_light_day_phase_dragging = true)
	_light_day_phase_slider.drag_ended.connect(func(_changed: bool) -> void:
		_light_day_phase_dragging = false
		if is_instance_valid(_sim):
			_sim.day_phase_preview = -1.0)
	# (No reset — day phase is sim runtime state, not a user-default.)

	_light_day_length_value = Label.new()
	_light_day_length_slider = PanelTheme.add_slider_row(
		vbox, tr("Day length (seconds)"), 30.0, 3600.0, 15.0, _light_day_length_value)
	_light_day_length_slider.value_changed.connect(_on_day_length_changed)
	_attach_reset(_light_day_length_slider, "day_length_s")

	_light_sunset_drama_value = Label.new()
	_light_sunset_drama_slider = PanelTheme.add_slider_row(
		vbox, tr("Sunset drama"), 0.0, 2.5, 0.01, _light_sunset_drama_value)
	_light_sunset_drama_slider.value_changed.connect(_on_sunset_drama_changed)
	_attach_reset(_light_sunset_drama_slider, "sunset_drama")

	_light_global_intensity_value = Label.new()
	_light_global_intensity_slider = PanelTheme.add_slider_row(
		vbox, tr("Global intensity"), 0.0, 1.0, 0.01, _light_global_intensity_value)
	_light_global_intensity_slider.value_changed.connect(_on_global_intensity_changed)
	_attach_reset(_light_global_intensity_slider, "global_intensity")

	_light_global_warmth_value = Label.new()
	_light_global_warmth_slider = PanelTheme.add_slider_row(
		vbox, tr("Global warmth"), 0.0, 1.0, 0.01, _light_global_warmth_value)
	_light_global_warmth_slider.value_changed.connect(_on_global_warmth_changed)
	_light_global_warmth_slider.tooltip_text = tr("Warmth of the room light. The number beside it is an approximate colour temperature.")
	_attach_reset(_light_global_warmth_slider, "global_warmth")

	_light_ambient_floor_value = Label.new()
	_light_ambient_floor_slider = PanelTheme.add_slider_row(
		vbox, tr("Ambient fill"), 0.0, 1.0, 0.01, _light_ambient_floor_value)
	_light_ambient_floor_slider.value_changed.connect(_on_ambient_floor_changed)
	_attach_reset(_light_ambient_floor_slider, "ambient_floor")

	_light_biolum_value = Label.new()
	_light_biolum_slider = PanelTheme.add_slider_row(
		vbox, tr("Bioluminescence ×"), 0.0, 3.0, 0.1, _light_biolum_value)
	_light_biolum_slider.value_changed.connect(_on_biolum_changed)
	_attach_reset(_light_biolum_slider, "biolum_multiplier")

	_add_light_section(vbox, tr("Water"))
	var water_row := HFlowContainer.new()
	water_row.add_theme_constant_override("h_separation", 6)
	water_row.add_theme_constant_override("v_separation", 6)
	vbox.add_child(water_row)
	var clear_water := Button.new()
	clear_water.text = tr("Current")
	clear_water.tooltip_text = tr("Keep the tank's own water colour.")
	clear_water.pressed.connect(_on_water_preset.bind(""))
	water_row.add_child(clear_water)
	for preset_id in WorldAtmosphere.WATER_PRESETS.keys():
		var spec: Dictionary = WorldAtmosphere.WATER_PRESETS[preset_id]
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(16, 16)
		swatch.color = spec.get("swatch", Color.WHITE)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(swatch)
		var chip_btn := Button.new()
		chip_btn.text = tr(String(spec.get("label", preset_id)))
		chip_btn.pressed.connect(_on_water_preset.bind(String(preset_id)))
		chip.add_child(chip_btn)
		water_row.add_child(chip)
	var shallow_pick := ColorPickerButton.new()
	shallow_pick.text = tr("Shallow")
	shallow_pick.custom_minimum_size = Vector2(88, 28)
	shallow_pick.color = cfg_water_color("water_shallow")
	shallow_pick.color_changed.connect(_on_custom_water.bind("water_shallow"))
	water_row.add_child(shallow_pick)
	var deep_pick := ColorPickerButton.new()
	deep_pick.text = tr("Deep")
	deep_pick.custom_minimum_size = Vector2(72, 28)
	deep_pick.color = cfg_water_color("water_deep")
	deep_pick.color_changed.connect(_on_custom_water.bind("water_deep"))
	water_row.add_child(deep_pick)

	_light_clarity_value = Label.new()
	_light_clarity_slider = PanelTheme.add_slider_row(
		vbox, tr("Clarity"), -1.0, 1.0, 0.05, _light_clarity_value)
	_light_clarity_slider.value_changed.connect(_on_water_clarity_changed)
	_light_wave_value = Label.new()
	_light_wave_slider = PanelTheme.add_slider_row(
		vbox, tr("Waves"), 0.0, 2.0, 0.05, _light_wave_value)
	_light_wave_slider.value_changed.connect(_on_water_wave_changed)
	_light_sparkle_value = Label.new()
	_light_sparkle_slider = PanelTheme.add_slider_row(
		vbox, tr("Sparkle"), 0.0, 2.0, 0.05, _light_sparkle_value)
	_light_sparkle_slider.value_changed.connect(_on_water_sparkle_changed)

	# Sun direction 2D pad. Click/drag inside the box to set yaw (X axis) and
	# pitch (Y axis). The pad mirrors cfg.light_yaw + cfg.light_pitch and
	# replaces the two separate sliders that used to live in Settings.
	_light_sun_pad = _make_sun_direction_pad(vbox)

	# Phase chips — quick jump-to-anchor buttons under the Day phase slider.
	# Trivial code, big convenience: tap to land on dawn/noon/dusk/midnight.
	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", 6)
	vbox.add_child(chip_row)
	var chip_lbl := Label.new()
	chip_lbl.text = tr("Jump")
	chip_lbl.custom_minimum_size = Vector2(42, 0)
	chip_row.add_child(chip_lbl)
	var chip_flow := HFlowContainer.new()
	chip_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip_flow.add_theme_constant_override("h_separation", 6)
	chip_flow.add_theme_constant_override("v_separation", 4)
	chip_row.add_child(chip_flow)
	for chip in [
		{"label": tr("Dawn"), "phase": 0.0},
		{"label": tr("Noon"), "phase": 0.25},
		{"label": tr("Dusk"), "phase": 0.5},
		{"label": tr("Night"), "phase": 0.75},
	]:
		var b := Button.new()
		b.text = String(chip["label"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 0)
		var p: float = float(chip["phase"])
		b.pressed.connect(func(): _jump_to_phase(p))
		chip_flow.add_child(b)


func _build_light_fixture_section(vbox: VBoxContainer) -> void:
	# ---- Tank fixture section ----
	_add_light_section(vbox, tr("Tank fixture"))

	_light_tank_check = CheckBox.new()
	_light_tank_check.text = tr("Aquarium lamp on")
	_light_tank_check.tooltip_text = tr("Switch the aquarium fixture off at any time. Daylight and moonlight have separate controls.")
	_light_tank_check.toggled.connect(_on_light_tank_toggled)
	vbox.add_child(_light_tank_check)
	_attach_reset(_light_tank_check, "tank_lights_on")

	_light_fixture_cycle_check = CheckBox.new()
	_light_fixture_cycle_check.text = tr("Follow daylight cycle")
	_light_fixture_cycle_check.tooltip_text = tr("An automatic photoperiod gives plants light during the day and animals darkness at night. Turn off to keep the lamp on continuously.")
	_light_fixture_cycle_check.toggled.connect(_on_fixture_cycle_toggled)
	vbox.add_child(_light_fixture_cycle_check)
	_attach_reset(_light_fixture_cycle_check, "fixture_follow_day_cycle")
	_light_fixture_status = PanelTheme.make_description()
	vbox.add_child(_light_fixture_status)
	_light_plant_hint = Label.new()
	_light_plant_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_light_plant_hint.add_theme_color_override("font_color", Color(0.62, 0.78, 0.55))
	vbox.add_child(_light_plant_hint)

	_light_heater_check = CheckBox.new()
	_light_heater_check.text = tr("Substrate heater on")
	_light_heater_check.toggled.connect(_on_heater_toggled)
	vbox.add_child(_light_heater_check)
	_attach_reset(_light_heater_check, "heater_enabled")

	_light_fixture_intensity_value = Label.new()
	_light_fixture_intensity_slider = PanelTheme.add_slider_row(
		vbox, tr("Fixture intensity"), 0.0, 1.5, 0.01, _light_fixture_intensity_value)
	_light_fixture_intensity_slider.value_changed.connect(_on_fixture_intensity_changed)
	_attach_reset(_light_fixture_intensity_slider, "tank_fixture_intensity")

	_light_fixture_color_picker = _make_color_row(vbox, tr("Fixture color"),
		_on_fixture_color_changed)
	_attach_reset(_light_fixture_color_picker, "tank_fixture_color")
	_add_light_tint_swatches(vbox)

	_light_beams_check = CheckBox.new()
	_light_beams_check.text = tr("Visible light shafts")
	_light_beams_check.tooltip_text = tr("Soft shafts show light scattering in the water. This changes their appearance, not the amount of light reaching plants.")
	_light_beams_check.toggled.connect(_on_light_beams_toggled)
	vbox.add_child(_light_beams_check)
	_attach_reset(_light_beams_check, "light_volumetric")
	_light_beam_strength_value = Label.new()
	_light_beam_strength_slider = PanelTheme.add_slider_row(
		vbox, tr("Shaft opacity"), 0.0, 2.0, 0.01, _light_beam_strength_value)
	_light_beam_strength_slider.tooltip_text = tr("Visible shaft opacity. A gentle setting preserves the tank's colors.")
	_light_beam_strength_slider.value_changed.connect(_on_beam_strength_changed)
	_attach_reset(_light_beam_strength_slider, "beam_strength")

	_light_room_darkness_value = Label.new()
	_light_room_darkness_slider = PanelTheme.add_slider_row(
		vbox, tr("Dim the room"), 0.0, 1.0, 0.01, _light_room_darkness_value)
	_light_room_darkness_slider.tooltip_text = tr("Reduce light in the room around the tank while retaining the aquarium lamp.")
	_light_room_darkness_slider.value_changed.connect(_on_room_darkness_changed)
	_attach_reset(_light_room_darkness_slider, "room_darkness")
	_light_tank_glow_value = Label.new()
	_light_tank_glow_slider = PanelTheme.add_slider_row(
		vbox, tr("Tank glow"), 0.0, 1.0, 0.01, _light_tank_glow_value)
	_light_tank_glow_slider.tooltip_text = tr("While the lamp is on, the tank lights its room: a brighter surface, a dimmer room, light spilling onto the desk.")
	_light_tank_glow_slider.value_changed.connect(_on_tank_glow_changed)
	_attach_reset(_light_tank_glow_slider, "tank_glow")

	_light_caustics_check = CheckBox.new()
	_light_caustics_check.text = tr("Show surface caustics")
	_light_caustics_check.toggled.connect(_on_light_caustics_toggled)
	vbox.add_child(_light_caustics_check)
	_attach_reset(_light_caustics_check, "light_caustics")

	_light_caustic_strength_value = Label.new()
	_light_caustic_strength_slider = PanelTheme.add_slider_row(
		vbox, tr("Caustic strength"), 0.0, 2.0, 0.01, _light_caustic_strength_value)
	_light_caustic_strength_slider.value_changed.connect(_on_caustic_strength_changed)
	_attach_reset(_light_caustic_strength_slider, "caustic_intensity_user")


func _build_light_accent_section(vbox: VBoxContainer) -> void:
	# ---- Accent & moonlight section ----
	_add_light_section(vbox, tr("Accent & moonlight"))

	_light_backlight_check = CheckBox.new()
	_light_backlight_check.text = tr("Rear foliage light")
	_light_backlight_check.toggled.connect(_on_backlight_toggled)
	vbox.add_child(_light_backlight_check)
	_attach_reset(_light_backlight_check, "backlight_enabled")
	_light_backlight_intensity_value = Label.new()
	_light_backlight_intensity_slider = PanelTheme.add_slider_row(
		vbox, tr("Rear intensity"), 0.0, 1.5, 0.01, _light_backlight_intensity_value)
	_light_backlight_intensity_slider.value_changed.connect(_on_backlight_intensity_changed)
	_attach_reset(_light_backlight_intensity_slider, "backlight_intensity")
	_light_backlight_color_picker = _make_color_row(vbox, tr("Rear color"), _on_backlight_color_changed)
	_attach_reset(_light_backlight_color_picker, "backlight_color")

	_light_moon_check = CheckBox.new()
	_light_moon_check.text = tr("Moonlight at night")
	_light_moon_check.toggled.connect(_on_moon_toggled)
	vbox.add_child(_light_moon_check)
	_attach_reset(_light_moon_check, "moonlight_enabled")
	_light_moon_intensity_value = Label.new()
	_light_moon_intensity_slider = PanelTheme.add_slider_row(
		vbox, tr("Moon intensity"), 0.0, 1.0, 0.01, _light_moon_intensity_value)
	_light_moon_intensity_slider.value_changed.connect(_on_moon_intensity_changed)
	_attach_reset(_light_moon_intensity_slider, "moonlight_intensity")
	_light_moon_color_picker = _make_color_row(vbox, tr("Moon color"), _on_moon_color_changed)
	_attach_reset(_light_moon_color_picker, "moonlight_color")

	_light_accent1_check = CheckBox.new()
	_light_accent1_check.text = tr("Front-left accent")
	_light_accent1_check.toggled.connect(_on_accent1_toggled)
	vbox.add_child(_light_accent1_check)
	_attach_reset(_light_accent1_check, "accent1_enabled")
	_light_accent1_intensity_value = Label.new()
	_light_accent1_intensity_slider = PanelTheme.add_slider_row(
		vbox, tr("Accent 1 intensity"), 0.0, 1.5, 0.01, _light_accent1_intensity_value)
	_light_accent1_intensity_slider.value_changed.connect(_on_accent1_intensity_changed)
	_attach_reset(_light_accent1_intensity_slider, "accent1_intensity")
	_light_accent1_color_picker = _make_color_row(vbox, tr("Accent 1 color"), _on_accent1_color_changed)
	_attach_reset(_light_accent1_color_picker, "accent1_color")

	_light_accent2_check = CheckBox.new()
	_light_accent2_check.text = tr("Back-right accent")
	_light_accent2_check.toggled.connect(_on_accent2_toggled)
	vbox.add_child(_light_accent2_check)
	_attach_reset(_light_accent2_check, "accent2_enabled")
	_light_accent2_intensity_value = Label.new()
	_light_accent2_intensity_slider = PanelTheme.add_slider_row(
		vbox, tr("Accent 2 intensity"), 0.0, 1.5, 0.01, _light_accent2_intensity_value)
	_light_accent2_intensity_slider.value_changed.connect(_on_accent2_intensity_changed)
	_attach_reset(_light_accent2_intensity_slider, "accent2_intensity")
	_light_accent2_color_picker = _make_color_row(vbox, tr("Accent 2 color"), _on_accent2_color_changed)
	_attach_reset(_light_accent2_color_picker, "accent2_color")


func _build_light_postprocess_section(vbox: VBoxContainer) -> void:
	# ---- Post-process section ----
	_add_light_section(vbox, tr("Post-process"))

	_light_pp_vignette_value = Label.new()
	_light_pp_vignette_slider = PanelTheme.add_slider_row(
		vbox, tr("Vignette"), 0.0, 1.0, 0.01, _light_pp_vignette_value)
	_light_pp_vignette_slider.value_changed.connect(_on_pp_vignette_changed)
	_attach_reset(_light_pp_vignette_slider, "pp_vignette_strength")

	_light_pp_vignette_falloff_value = Label.new()
	_light_pp_vignette_falloff_slider = PanelTheme.add_slider_row(
		vbox, tr("Vignette falloff"), 0.5, 4.0, 0.1, _light_pp_vignette_falloff_value)
	_light_pp_vignette_falloff_slider.value_changed.connect(_on_pp_vignette_falloff_changed)
	_attach_reset(_light_pp_vignette_falloff_slider, "pp_vignette_falloff")

	_light_pp_bloom_threshold_value = Label.new()
	_light_pp_bloom_threshold_slider = PanelTheme.add_slider_row(
		vbox, tr("Bloom threshold"), 0.0, 1.0, 0.01, _light_pp_bloom_threshold_value)
	_light_pp_bloom_threshold_slider.value_changed.connect(_on_pp_bloom_threshold_changed)
	_attach_reset(_light_pp_bloom_threshold_slider, "pp_bloom_threshold")

	_light_pp_bloom_strength_value = Label.new()
	_light_pp_bloom_strength_slider = PanelTheme.add_slider_row(
		vbox, tr("Bloom strength"), 0.0, 1.0, 0.01, _light_pp_bloom_strength_value)
	_light_pp_bloom_strength_slider.value_changed.connect(_on_pp_bloom_strength_changed)
	_attach_reset(_light_pp_bloom_strength_slider, "pp_bloom_strength")

	_light_selective_glow_value = Label.new()
	_light_selective_glow_slider = PanelTheme.add_slider_row(
		vbox, tr("Selective glow"), 0.0, 1.5, 0.01, _light_selective_glow_value)
	_light_selective_glow_slider.value_changed.connect(_on_selective_glow_changed)
	_attach_reset(_light_selective_glow_slider, "selective_glow_strength")

	_light_pp_outline_value = Label.new()
	_light_pp_outline_slider = PanelTheme.add_slider_row(
		vbox, tr("Edge outline"), 0.0, 1.0, 0.01, _light_pp_outline_value)
	_light_pp_outline_slider.value_changed.connect(_on_pp_outline_changed)
	_attach_reset(_light_pp_outline_slider, "outline_strength")

	_light_pp_dither_value = Label.new()
	_light_pp_dither_slider = PanelTheme.add_slider_row(
		vbox, tr("Dither"), 0.0, 1.0, 0.01, _light_pp_dither_value)
	_light_pp_dither_slider.value_changed.connect(_on_pp_dither_changed)
	_attach_reset(_light_pp_dither_slider, "dither_strength")

	_light_pp_crt_value = Label.new()
	_light_pp_crt_slider = PanelTheme.add_slider_row(
		vbox, tr("CRT scanline"), 0.0, 1.0, 0.01, _light_pp_crt_value)
	_light_pp_crt_slider.value_changed.connect(_on_pp_crt_changed)
	_attach_reset(_light_pp_crt_slider, "crt_strength")

	_light_pp_region_dither_check = CheckBox.new()
	_light_pp_region_dither_check.text = tr("Region-aware dither")
	_light_pp_region_dither_check.toggled.connect(_on_pp_region_dither_toggled)
	vbox.add_child(_light_pp_region_dither_check)
	_attach_reset(_light_pp_region_dither_check, "dither_region_aware")

	_light_pp_bank_lock_check = CheckBox.new()
	_light_pp_bank_lock_check.text = tr("Keep colors in hue families")
	_light_pp_bank_lock_check.toggled.connect(_on_pp_bank_lock_toggled)
	vbox.add_child(_light_pp_bank_lock_check)
	_attach_reset(_light_pp_bank_lock_check, "palette_bank_lock")


func _build_light_tod_section(vbox: VBoxContainer) -> void:
	# ---- Per-phase color override section (#14) ----
	_add_light_section(vbox, tr("Per-phase colors"))

	_light_tod_override_check = CheckBox.new()
	_light_tod_override_check.text = tr("Custom time-of-day colors")
	_light_tod_override_check.toggled.connect(_on_tod_override_toggled)
	vbox.add_child(_light_tod_override_check)
	_attach_reset(_light_tod_override_check, "tod_use_overrides")

	_light_tod_dawn_picker = _make_color_row(vbox, tr("Dawn"), _on_tod_dawn_changed)
	_attach_reset(_light_tod_dawn_picker, "tod_dawn_color")
	_light_tod_day_picker = _make_color_row(vbox, tr("Day (noon)"), _on_tod_day_changed)
	_attach_reset(_light_tod_day_picker, "tod_day_color")
	_light_tod_dusk_picker = _make_color_row(vbox, tr("Dusk"), _on_tod_dusk_changed)
	_attach_reset(_light_tod_dusk_picker, "tod_dusk_color")
	_light_tod_night_picker = _make_color_row(vbox, tr("Night"), _on_tod_night_changed)
	_attach_reset(_light_tod_night_picker, "tod_night_color")



const _LIGHT_DEFAULTS: Dictionary = {
	"light_master_enabled": true,
	"day_cycle_enabled": true,
	"day_follows_clock": false,
	"day_length_s": 360.0,
	"sunset_drama": 0.75,
	"global_intensity": 0.5,
	"global_warmth": 0.6,
	"tank_lights_on": true,
	"fixture_follow_day_cycle": true,
	"heater_enabled": true,
	"tank_fixture_intensity": 0.5,
	"tank_fixture_color": Color(1.0, 0.95, 0.85),
	"light_volumetric": true,
	"beam_strength": 1.0,
	"room_darkness": 0.0,
	"tank_glow": 0.8,
	"light_caustics": true,
	"caustic_intensity_user": 1.0,
	"moonlight_enabled": true,
	"moonlight_intensity": 0.4,
	"moonlight_color": Color(0.55, 0.70, 1.0),
	"backlight_enabled": false,
	"backlight_intensity": 0.0,
	"backlight_color": Color(1.0, 0.62, 0.28),
	"accent1_enabled": false,
	"accent1_intensity": 0.6,
	"accent1_color": Color(1.0, 0.45, 0.75),
	"accent2_enabled": false,
	"accent2_intensity": 0.6,
	"accent2_color": Color(0.45, 0.85, 1.0),
	"pp_vignette_strength": 0.24,
	"pp_vignette_falloff": 1.6,
	"pp_bloom_threshold": 0.72,
	"pp_bloom_strength": 0.68,
	"outline_strength": 0.0,
	"dither_strength": 0.72,
	"crt_strength": 0.0,
	"dither_region_aware": true,
	"palette_bank_lock": true,
	"ambient_floor": 0.0,
	"biolum_multiplier": 1.0,
	"tod_use_overrides": false,
	"tod_dawn_color": Color(1.02, 0.88, 0.82),
	"tod_day_color": Color(1.00, 1.00, 1.00),
	"tod_dusk_color": Color(1.04, 0.82, 0.70),
	"tod_night_color": Color(0.38, 0.42, 0.52),
}


# Attach a small "↻" reset button to the right of an HSlider / CheckBox /
# ColorPickerButton, looking up its default from _LIGHT_DEFAULTS by key.
# Setting the control programmatically fires its change signal, so cfg
# and value label both update.
func _attach_reset(control: Control, cfg_key: String) -> void:
	if not is_instance_valid(control):
		return
	var row: Node = control.get_parent()
	if row == null:
		return
	if not _LIGHT_DEFAULTS.has(cfg_key):
		return
	# Checkboxes were direct children of the section's VBox, so adding the
	# reset to their parent created a full extra row for each small arrow.
	# Give each toggle a real row, preserving its section order.
	if control is CheckBox and row is VBoxContainer:
		var index: int = control.get_index()
		row.remove_child(control)
		var toggle_row := HBoxContainer.new()
		toggle_row.add_theme_constant_override("separation", 8)
		row.add_child(toggle_row)
		row.move_child(toggle_row, index)
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toggle_row.add_child(control)
		row = toggle_row
	var default_v: Variant = _LIGHT_DEFAULTS[cfg_key]
	var btn := Button.new()
	btn.text = "↻"
	btn.tooltip_text = tr("Reset to default")
	btn.custom_minimum_size = Vector2(22, 0)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_color_override("font_color", Color(0.7, 0.78, 0.85, 0.7))
	btn.pressed.connect(func():
		if not is_instance_valid(control):
			return
		if control is HSlider:
			(control as HSlider).value = float(default_v)
		elif control is CheckBox:
			(control as CheckBox).button_pressed = bool(default_v)
		elif control is ColorPickerButton:
			var cb: ColorPickerButton = control
			cb.color = default_v
			cb.color_changed.emit(default_v)
	)
	row.add_child(btn)


func _make_sun_direction_pad(parent: Node) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var l := Label.new()
	l.text = tr("Sun direction")
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(120, 90)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_STOP
	pad.gui_input.connect(_on_sun_pad_input.bind(pad))
	pad.draw.connect(_on_sun_pad_draw.bind(pad))
	row.add_child(pad)
	return pad


func _on_sun_pad_input(ev: InputEvent, pad: Control) -> void:
	if not is_instance_valid(pad):
		return
	var drag: bool = false
	var pos: Vector2 = Vector2.ZERO
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			drag = true
			pos = mb.position
	elif ev is InputEventMouseMotion:
		var mm: InputEventMouseMotion = ev
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			drag = true
			pos = mm.position
	if not drag:
		return
	var sz: Vector2 = pad.size
	if sz.x <= 0.0 or sz.y <= 0.0:
		return
	# Locals named `light_yaw_v` / `light_pitch_v` to avoid shadowing the
	# camera's `yaw` / `pitch` class members at line 180/181.
	var light_yaw_v: float = clampf(pos.x / sz.x, 0.0, 1.0)
	var light_pitch_v: float = clampf(pos.y / sz.y, 0.0, 1.0)
	var cfg := _cfg()
	if cfg != null:
		cfg.light_yaw = light_yaw_v
		cfg.light_pitch = light_pitch_v
	pad.queue_redraw()
	_light_mark_custom()


func _on_sun_pad_draw(pad: Control) -> void:
	if not is_instance_valid(pad):
		return
	var sz: Vector2 = pad.size
	# Background frame
	pad.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.10, 0.12, 0.18, 0.95), true)
	pad.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.35, 0.45, 0.6, 0.6), false)
	# Faint cross
	pad.draw_line(Vector2(sz.x * 0.5, 0), Vector2(sz.x * 0.5, sz.y),
		Color(0.4, 0.45, 0.55, 0.4))
	pad.draw_line(Vector2(0, sz.y * 0.5), Vector2(sz.x, sz.y * 0.5),
		Color(0.4, 0.45, 0.55, 0.4))
	# Marker for the current sun position
	var cfg := _cfg()
	if cfg == null:
		return
	# See _on_sun_pad_input — these locals avoid shadowing camera yaw/pitch.
	var light_yaw_v: float = clampf(float(cfg.light_yaw), 0.0, 1.0)
	var light_pitch_v: float = clampf(float(cfg.light_pitch), 0.0, 1.0)
	var p: Vector2 = Vector2(light_yaw_v * sz.x, light_pitch_v * sz.y)
	pad.draw_circle(p, 5.0, Color(1.0, 0.85, 0.45, 0.9))
	pad.draw_circle(p, 2.0, Color(1.0, 1.0, 1.0, 1.0))


# Snap day_phase to one of the four anchors and refresh the slider/value
# label so the UI reflects the jump immediately.
func _jump_to_phase(p: float) -> void:
	if is_instance_valid(_sim):
		_sim.day_phase = fposmod(p, 1.0)
	if is_instance_valid(_light_day_phase_slider):
		_light_day_phase_slider.set_value_no_signal(p)
	if is_instance_valid(_light_day_phase_value):
		_light_day_phase_value.text = _day_phase_label(p)
	_refresh_fixture_status()


# Helper for "label  [ColorPickerButton]" rows in the Light popup. Keeps the
# section markup consistent without dragging in a third PanelTheme variant.
func _make_color_row(parent: Node, label_text: String, on_changed: Callable) -> ColorPickerButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	var btn := ColorPickerButton.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 26)
	btn.edit_alpha = false
	btn.color_changed.connect(on_changed)
	row.add_child(btn)
	return btn


func _add_light_tint_swatches(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var swatches: Array = [
		["Day", Color(1.0, 0.98, 0.94)],
		["Warm", Color(1.0, 0.92, 0.78)],
		["Pink", Color(1.0, 0.74, 0.90)],
		["Actinic", Color(0.55, 0.72, 1.0)],
		["Moon", Color(0.70, 0.80, 1.0)],
		["Amber", Color(1.0, 0.72, 0.40)],
	]
	for entry in swatches:
		var button := Button.new()
		button.text = str(entry[0])
		button.tooltip_text = tr("Lamp tint. Daylight stays white. The others shift the fixture without replacing its colour.")
		button.pressed.connect(_on_light_tint_swatch.bind(entry[1]))
		row.add_child(button)


func _on_light_tint_swatch(tint: Color) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	cfg.light_tint_rgb = tint


func _add_light_section(parent: Node, label_text: String) -> void:
	parent.add_child(PanelTheme.make_spacer(4))
	var hdr := Label.new()
	hdr.text = label_text
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", Color(0.72, 0.78, 0.85, 0.85))
	hdr.set_meta("explore_section", true)
	parent.add_child(hdr)
	parent.add_child(PanelTheme.make_rule())


func _pull_light_panel_values() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	# Suppress the "user touched a control → switch to Custom" hook while we
	# rewrite UI state from cfg.
	_light_applying_preset = true
	if is_instance_valid(_light_preset_option):
		# A removed or imported preset must not leave the previous look's
		# name selected. Opening the panel still preserves the saved values.
		_light_preset_option.select(0)
		var slug: String = String(cfg.lighting_preset)
		for i in _light_preset_option.item_count:
			if String(_light_preset_option.get_item_metadata(i)) == slug:
				_light_preset_option.select(i)
				break
	if is_instance_valid(_light_master_check):
		_light_master_check.set_pressed_no_signal(bool(cfg.light_master_enabled))
	if is_instance_valid(_light_day_cycle_check):
		_light_day_cycle_check.set_pressed_no_signal(bool(cfg.day_cycle_enabled))
	if is_instance_valid(_light_day_phase_slider):
		var phase: float = float(_sim.day_phase) if is_instance_valid(_sim) else 0.25
		_light_day_phase_slider.set_value_no_signal(phase)
		_light_day_phase_value.text = _day_phase_label(phase)
	if is_instance_valid(_light_day_length_slider):
		_light_day_length_slider.set_value_no_signal(float(cfg.day_length_s))
		_light_day_length_value.text = _fmt_duration(float(cfg.day_length_s))
	if is_instance_valid(_light_sunset_drama_slider):
		_light_sunset_drama_slider.set_value_no_signal(float(cfg.sunset_drama))
		_light_sunset_drama_value.text = "%.2f" % float(cfg.sunset_drama)
	if is_instance_valid(_light_global_intensity_slider):
		_light_global_intensity_slider.set_value_no_signal(float(cfg.global_intensity))
		_light_global_intensity_value.text = "%.2f" % float(cfg.global_intensity)
	if is_instance_valid(_light_global_warmth_slider):
		_light_global_warmth_slider.set_value_no_signal(float(cfg.global_warmth))
		_light_global_warmth_value.text = "%d K" % _warmth_kelvin(float(cfg.global_warmth))
	if is_instance_valid(_light_tank_check):
		_light_tank_check.set_pressed_no_signal(bool(cfg.tank_lights_on))
	if is_instance_valid(_light_fixture_cycle_check):
		_light_fixture_cycle_check.set_pressed_no_signal(bool(cfg.fixture_follow_day_cycle))
	if is_instance_valid(_light_heater_check):
		_light_heater_check.set_pressed_no_signal(bool(cfg.heater_enabled))
	if is_instance_valid(_light_caustics_check):
		_light_caustics_check.set_pressed_no_signal(bool(cfg.light_caustics))
	if is_instance_valid(_light_fixture_intensity_slider):
		_light_fixture_intensity_slider.set_value_no_signal(float(cfg.tank_fixture_intensity))
		_light_fixture_intensity_value.text = "%.2f" % float(cfg.tank_fixture_intensity)
	if is_instance_valid(_light_fixture_color_picker):
		_light_fixture_color_picker.color = cfg.tank_fixture_color
	if is_instance_valid(_light_beams_check):
		_light_beams_check.set_pressed_no_signal(bool(cfg.light_volumetric))
	if is_instance_valid(_light_beam_strength_slider):
		_light_beam_strength_slider.set_value_no_signal(float(cfg.beam_strength))
		_light_beam_strength_value.text = "%.2f" % float(cfg.beam_strength)
	if is_instance_valid(_light_room_darkness_slider):
		_light_room_darkness_slider.set_value_no_signal(float(cfg.room_darkness))
		_light_room_darkness_value.text = "%.2f" % float(cfg.room_darkness)
	if is_instance_valid(_light_tank_glow_slider):
		_light_tank_glow_slider.set_value_no_signal(float(cfg.tank_glow))
		_light_tank_glow_value.text = "%.2f" % float(cfg.tank_glow)
	if is_instance_valid(_light_backlight_check):
		_light_backlight_check.set_pressed_no_signal(bool(cfg.backlight_enabled))
	if is_instance_valid(_light_backlight_intensity_slider):
		_light_backlight_intensity_slider.set_value_no_signal(float(cfg.backlight_intensity))
		_light_backlight_intensity_value.text = "%.2f" % float(cfg.backlight_intensity)
	if is_instance_valid(_light_backlight_color_picker):
		_light_backlight_color_picker.color = cfg.backlight_color
	if is_instance_valid(_light_moon_check):
		_light_moon_check.set_pressed_no_signal(bool(cfg.moonlight_enabled))
	if is_instance_valid(_light_moon_intensity_slider):
		_light_moon_intensity_slider.set_value_no_signal(float(cfg.moonlight_intensity))
		_light_moon_intensity_value.text = "%.2f" % float(cfg.moonlight_intensity)
	if is_instance_valid(_light_moon_color_picker):
		_light_moon_color_picker.color = cfg.moonlight_color
	if _light_accent1_check != null:
		_light_accent1_check.set_pressed_no_signal(bool(cfg.accent1_enabled))
	if _light_accent1_intensity_slider != null:
		_light_accent1_intensity_slider.set_value_no_signal(float(cfg.accent1_intensity))
		_light_accent1_intensity_value.text = "%.2f" % float(cfg.accent1_intensity)
	if _light_accent1_color_picker != null:
		_light_accent1_color_picker.color = cfg.accent1_color
	if _light_accent2_check != null:
		_light_accent2_check.set_pressed_no_signal(bool(cfg.accent2_enabled))
	if _light_accent2_intensity_slider != null:
		_light_accent2_intensity_slider.set_value_no_signal(float(cfg.accent2_intensity))
		_light_accent2_intensity_value.text = "%.2f" % float(cfg.accent2_intensity)
	if _light_accent2_color_picker != null:
		_light_accent2_color_picker.color = cfg.accent2_color
	if is_instance_valid(_light_pp_vignette_slider):
		_light_pp_vignette_slider.set_value_no_signal(float(cfg.pp_vignette_strength))
		_light_pp_vignette_value.text = "%.2f" % float(cfg.pp_vignette_strength)
	if is_instance_valid(_light_pp_bloom_threshold_slider):
		_light_pp_bloom_threshold_slider.set_value_no_signal(float(cfg.pp_bloom_threshold))
		_light_pp_bloom_threshold_value.text = "%.2f" % float(cfg.pp_bloom_threshold)
	if is_instance_valid(_light_pp_bloom_strength_slider):
		_light_pp_bloom_strength_slider.set_value_no_signal(float(cfg.pp_bloom_strength))
		_light_pp_bloom_strength_value.text = "%.2f" % float(cfg.pp_bloom_strength)
	if is_instance_valid(_light_selective_glow_slider):
		_light_selective_glow_slider.set_value_no_signal(float(cfg.selective_glow_strength))
		_light_selective_glow_value.text = "%.2f" % float(cfg.selective_glow_strength)
	if is_instance_valid(_light_pp_outline_slider):
		_light_pp_outline_slider.set_value_no_signal(float(cfg.outline_strength))
		_light_pp_outline_value.text = "%.2f" % float(cfg.outline_strength)
	if is_instance_valid(_light_pp_dither_slider):
		_light_pp_dither_slider.set_value_no_signal(float(cfg.dither_strength))
		_light_pp_dither_value.text = "%.2f" % float(cfg.dither_strength)
	if is_instance_valid(_light_pp_crt_slider):
		_light_pp_crt_slider.set_value_no_signal(float(cfg.crt_strength))
		_light_pp_crt_value.text = "%.2f" % float(cfg.crt_strength)
	if is_instance_valid(_light_pp_vignette_falloff_slider):
		_light_pp_vignette_falloff_slider.set_value_no_signal(float(cfg.pp_vignette_falloff))
		_light_pp_vignette_falloff_value.text = "%.2f" % float(cfg.pp_vignette_falloff)
	if is_instance_valid(_light_pp_region_dither_check):
		_light_pp_region_dither_check.set_pressed_no_signal(bool(cfg.dither_region_aware))
	if is_instance_valid(_light_pp_bank_lock_check):
		_light_pp_bank_lock_check.set_pressed_no_signal(bool(cfg.palette_bank_lock))
	if is_instance_valid(_light_ambient_floor_slider):
		_light_ambient_floor_slider.set_value_no_signal(float(cfg.ambient_floor))
		_light_ambient_floor_value.text = "%.2f" % float(cfg.ambient_floor)
	if is_instance_valid(_light_biolum_slider):
		_light_biolum_slider.set_value_no_signal(float(cfg.biolum_multiplier))
		_light_biolum_value.text = "%.2f" % float(cfg.biolum_multiplier)
	if is_instance_valid(_light_clarity_slider):
		_light_clarity_slider.set_value_no_signal(float(cfg.get("water_clarity_bias")))
		_light_clarity_value.text = "%.2f" % float(cfg.get("water_clarity_bias"))
	if is_instance_valid(_light_wave_slider):
		_light_wave_slider.set_value_no_signal(float(cfg.get("water_wave_scale")))
		_light_wave_value.text = "%.2f" % float(cfg.get("water_wave_scale"))
	if is_instance_valid(_light_sparkle_slider):
		_light_sparkle_slider.set_value_no_signal(float(cfg.get("water_sparkle_scale")))
		_light_sparkle_value.text = "%.2f" % float(cfg.get("water_sparkle_scale"))
	if is_instance_valid(_light_caustic_strength_slider):
		_light_caustic_strength_slider.set_value_no_signal(float(cfg.caustic_intensity_user))
		_light_caustic_strength_value.text = "%.2f" % float(cfg.caustic_intensity_user)
	if is_instance_valid(_light_tod_override_check):
		_light_tod_override_check.set_pressed_no_signal(bool(cfg.tod_use_overrides))
	if is_instance_valid(_light_tod_dawn_picker):
		_light_tod_dawn_picker.color = cfg.tod_dawn_color
	if is_instance_valid(_light_tod_day_picker):
		_light_tod_day_picker.color = cfg.tod_day_color
	if is_instance_valid(_light_tod_dusk_picker):
		_light_tod_dusk_picker.color = cfg.tod_dusk_color
	if is_instance_valid(_light_tod_night_picker):
		_light_tod_night_picker.color = cfg.tod_night_color
	if is_instance_valid(_light_sun_pad):
		_light_sun_pad.queue_redraw()
	_refresh_fixture_status()
	_light_applying_preset = false


# Format a seconds count as "Xs" / "Xm" / "Xh" for the day-length slider value column.
func _fmt_duration(s: float) -> String:
	if s < 90.0:
		return "%ds" % int(s)
	if s < 3600.0:
		return "%dm" % int(round(s / 60.0))
	return "%.1fh" % (s / 3600.0)


# "0.62  dusk" — gives the slider both a numeric and a phase-word readout.
func _day_phase_label(p: float) -> String:
	return "%.2f  %s" % [p, _day_label(p)]


# While the Light panel is open and the cycle is running, mirror sim.day_phase
# into the slider so the user sees the sun actually moving. Skip when the
# user is grabbing the slider, otherwise the live update fights their drag.
func _refresh_light_panel_live() -> void:
	_refresh_fixture_status()
	if not is_instance_valid(_light_day_phase_slider) or not is_instance_valid(_sim):
		return
	var cfg := _cfg()
	if cfg == null or not SaveHelpers._flag(cfg.day_cycle_enabled, true):
		return
	if _light_day_phase_dragging:
		return
	var phase: float = float(_sim.day_phase)
	_light_day_phase_slider.set_value_no_signal(phase)
	if is_instance_valid(_light_day_phase_value):
		_light_day_phase_value.text = _day_phase_label(phase)


func _refresh_fixture_status() -> void:
	if not is_instance_valid(_light_fixture_status):
		return
	var cfg := _cfg()
	if cfg == null:
		return
	var status: String
	if not bool(cfg.light_master_enabled):
		status = tr("Aquarium lighting switched off at the master control.")
	elif not bool(cfg.tank_lights_on):
		status = tr("Aquarium lamp off. Daylight has separate controls.")
	elif float(cfg.tank_fixture_intensity) <= 0.001:
		status = tr("Aquarium lamp dimmed to zero.")
	elif bool(cfg.fixture_follow_day_cycle):
		var dl_now: float = SimGate.daylight(_sim, 1.0) if is_instance_valid(_sim) else 1.0
		var output: float = LightingRig.fixture_output(cfg, dl_now)
		if output <= 0.001:
			status = tr("Lamp resting for the night. Automatic light returns at dawn.")
		elif output < float(cfg.tank_fixture_intensity) * 0.95:
			status = tr("Automatic light: gentle sunrise / sunset fade.")
		else:
			status = tr("Lamp active on its daylight schedule.")
	else:
		status = tr("Lamp active continuously, including at night.")
	if _light_fixture_status.text != status:
		_light_fixture_status.text = status
	_refresh_plant_light_hint(cfg)


func _refresh_plant_light_hint(cfg: Node) -> void:
	if not is_instance_valid(_light_plant_hint):
		return
	var dl: float = SimGate.daylight(_sim, 1.0) if is_instance_valid(_sim) else 1.0
	var output: float = LightingRig.fixture_output(cfg, dl)
	var hint: String
	if output < 0.12 and dl < 0.3:
		hint = tr("Leaf: low light, slow growth")
	elif float(cfg.light_spectrum) >= 0.65:
		hint = tr("Leaf: warm spectrum, reds hold")
	elif output >= 0.5:
		hint = tr("Leaf: bright enough to grow")
	else:
		hint = tr("Leaf: moderate light")
	if _light_plant_hint.text != hint:
		_light_plant_hint.text = hint


func _note_light_edit() -> void:
	_light_player_until = Time.get_ticks_msec() + 450


func _step_palette_tint(tint_target: Vector3) -> void:
	if _palette_tint_smooth.length() < 0.02:
		_palette_tint_smooth = tint_target
		return
	var step: Vector3 = tint_target - _palette_tint_smooth
	var luma: float = absf(step.x) * 0.299 + absf(step.y) * 0.587 + absf(step.z) * 0.114
	var cap: float = 0.05 * maxf(get_process_delta_time() / 0.1, 0.25)
	if Time.get_ticks_msec() < _light_player_until:
		cap = 1.5
	if luma > cap and luma > 0.0001:
		step *= cap / luma
	_palette_tint_smooth += step


const _LIGHT_HOLD_KEYS: Array[String] = [
	"global_intensity", "global_warmth", "tank_fixture_intensity", "tank_fixture_color",
	"tank_lights_on", "room_darkness", "light_volumetric", "beam_strength",
	"lighting_preset", "pp_bloom_strength",
]


func _capture_light() -> Dictionary:
	var cfg := _cfg()
	var out: Dictionary = {}
	if cfg == null:
		return out
	for key in _LIGHT_HOLD_KEYS:
		out[key] = cfg.get(key)
	return out


func _apply_light_snapshot(snap: Dictionary) -> void:
	var hold_cfg := _cfg()
	if hold_cfg == null or snap.is_empty():
		return
	for key in snap.keys():
		hold_cfg.set(String(key), snap[key])
	_pull_light_panel_values()


func _begin_light_hold() -> void:
	if _light_before.is_empty():
		return
	_light_hold_live = _capture_light()
	_apply_light_snapshot(_light_before)


func _end_light_hold() -> void:
	if _light_hold_live.is_empty():
		return
	_apply_light_snapshot(_light_hold_live)
	_light_hold_live = {}


func _position_light_panel() -> void:
	_apply_panel_layout()


func _sync_light_btn() -> void:
	if not is_instance_valid(_light_btn):
		return
	var open: bool = is_instance_valid(_light_panel) and _light_panel.visible
	PanelTheme.style_rail_button(_light_btn, open)


# Any user-driven control change snaps the preset selector back to "Custom"
# so the dropdown doesn't lie about which preset is currently active. The
# _light_applying_preset guard skips this when we're the ones writing.
func _light_mark_custom() -> void:
	_note_light_edit()
	if _light_applying_preset:
		return
	var cfg := _cfg()
	if cfg != null:
		cfg.lighting_preset = "custom"
	if is_instance_valid(_light_preset_option) and _light_preset_option.item_count > 0:
		_light_preset_option.select(0)  # index 0 is Custom


func _on_light_tank_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tank_lights_on = v
	if not v:
		_good_night()
	_refresh_fixture_status()
	_light_mark_custom()


func _good_night() -> void:
	if _sim != null:
		for f in _sim.fish:
			if not is_instance_valid(f) or f.get("_dying") == true:
				continue
			f._interest_remaining = 0.0
			f.burst_remaining = 0.0
	_push_notification("story", "info", "Good night", "The fish are settling.", true)


func _on_fixture_cycle_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.fixture_follow_day_cycle = v
	_refresh_fixture_status()
	_light_mark_custom()


func _on_light_beams_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.light_volumetric = v
	_light_mark_custom()


func _on_beam_strength_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.beam_strength = v
	if is_instance_valid(_light_beam_strength_value):
		_light_beam_strength_value.text = "%.2f" % v
	_light_mark_custom()


func _on_room_darkness_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.room_darkness = v
	if is_instance_valid(_light_room_darkness_value):
		_light_room_darkness_value.text = "%.2f" % v
	_light_mark_custom()


func _on_tank_glow_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tank_glow = v
	if is_instance_valid(_light_tank_glow_value):
		_light_tank_glow_value.text = "%.2f" % v
	_light_mark_custom()


func _on_backlight_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.backlight_enabled = v
		# The saved default is off at zero intensity. Enabling that light
		# should produce a gentle visible fill on the first click.
		if v and float(cfg.backlight_intensity) <= 0.0:
			cfg.backlight_intensity = 0.45
			if is_instance_valid(_light_backlight_intensity_slider):
				_light_backlight_intensity_slider.set_value_no_signal(0.45)
				_light_backlight_intensity_value.text = "0.45"
	_light_mark_custom()


func _on_backlight_intensity_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.backlight_intensity = v
	if is_instance_valid(_light_backlight_intensity_value):
		_light_backlight_intensity_value.text = "%.2f" % v
	_light_mark_custom()


func _on_backlight_color_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.backlight_color = c
	_light_mark_custom()


func _on_heater_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.heater_enabled = v
	_light_mark_custom()


func _on_light_caustics_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.light_caustics = v
	_light_mark_custom()


func _on_global_intensity_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.global_intensity = v
	if is_instance_valid(_light_global_intensity_value):
		_light_global_intensity_value.text = "%.2f" % v
	_light_mark_custom()


func _on_global_warmth_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.global_warmth = v
	if is_instance_valid(_light_global_warmth_value):
		_light_global_warmth_value.text = "%d K" % _warmth_kelvin(v)
	_light_mark_custom()


func _on_fixture_intensity_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tank_fixture_intensity = v
	if is_instance_valid(_light_fixture_intensity_value):
		_light_fixture_intensity_value.text = "%.2f" % v
	_refresh_fixture_status()
	_light_mark_custom()


func _on_fixture_color_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tank_fixture_color = c
	_light_mark_custom()


func _on_light_master_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.light_master_enabled = v
	_refresh_fixture_status()
	_light_mark_custom()


func _on_day_cycle_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.day_cycle_enabled = v
	_light_mark_custom()


func _warmth_kelvin(v: float) -> int:
	return int(round(lerpf(7500.0, 2700.0, clampf(v, 0.0, 1.0))))


func _tod_beam_kelvin(phase: float) -> float:
	if phase < 0.25:
		return lerpf(_TOD_BEAM_KELVIN_DAWN, _TOD_BEAM_KELVIN_DAY, phase / 0.25)
	if phase < 0.5:
		return lerpf(_TOD_BEAM_KELVIN_DAY, _TOD_BEAM_KELVIN_DUSK, (phase - 0.25) / 0.25)
	if phase < 0.75:
		return lerpf(_TOD_BEAM_KELVIN_DUSK, _TOD_BEAM_KELVIN_NIGHT, (phase - 0.5) / 0.25)
	return lerpf(_TOD_BEAM_KELVIN_NIGHT, _TOD_BEAM_KELVIN_DAWN, (phase - 0.75) / 0.25)


func _kelvin_srgb(k: float) -> Vector3:
	var temp: float = maxf(k, 1000.0) / 100.0
	var r: float = 1.0
	var g: float
	var b: float
	if temp <= 66.0:
		g = 0.3900815787690196 * log(temp) - 0.6318414437886275
	else:
		r = 1.292936186062745 * pow(temp - 60.0, -0.1332047592)
		g = 1.129890859895294 * pow(temp - 60.0, -0.0755148492)
	if temp >= 66.0:
		b = 1.0
	elif temp <= 19.0:
		b = 0.0
	else:
		b = 0.543206789110178 * log(temp - 10.0) - 1.196254089147332
	return Vector3(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0))


func _kelvin_rgb_normalized(k: float) -> Vector3:
	var raw: Vector3 = _kelvin_srgb(k)
	var ref: Vector3 = _kelvin_srgb(_TOD_BEAM_KELVIN_DAY)
	return Vector3(
		raw.x / maxf(ref.x, 1e-4),
		raw.y / maxf(ref.y, 1e-4),
		raw.z / maxf(ref.z, 1e-4))


func _tod_sun_shadow_offset(phase: float) -> Vector2:
	var arc: float = (phase - 0.25) * TAU
	var elev: float = cos(arc)
	var stretch: float = (1.0 - elev) * 0.42
	return Vector2(sin(arc) * stretch, cos(arc) * stretch * 0.15)


func _scenario_key_floor() -> float:
	var cfg_k := _cfg()
	if cfg_k == null:
		return 0.62
	var preset: String = String(cfg_k.tank_preset).to_lower()
	if preset.contains("iwagumi"):
		return 0.72
	if preset.contains("blackwater") or preset.contains("tea"):
		return 0.48
	return 0.62


func _on_day_phase_changed(v: float) -> void:
	var phase: float = fposmod(v, 1.0)
	if _light_day_phase_dragging and is_instance_valid(_sim):
		_sim.day_phase_preview = phase
		if is_instance_valid(_light_day_phase_value):
			_light_day_phase_value.text = _day_phase_label(phase)
		_refresh_fixture_status()
		return
	if is_instance_valid(_sim):
		_sim.day_phase_preview = -1.0
		_sim.day_phase = phase
	if is_instance_valid(_light_day_phase_slider):
		_light_day_phase_slider.set_value_no_signal(phase)
	if is_instance_valid(_light_day_phase_value):
		_light_day_phase_value.text = _day_phase_label(phase)
	_refresh_fixture_status()
	# Day phase is a runtime value, not part of the preset definition, so
	# don't snap to Custom here — the user wants to scrub freely.


func _on_day_length_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.day_length_s = v
	if is_instance_valid(_light_day_length_value):
		_light_day_length_value.text = _fmt_duration(v)
	_light_mark_custom()


func _on_sunset_drama_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.sunset_drama = v
	if is_instance_valid(_light_sunset_drama_value):
		_light_sunset_drama_value.text = "%.2f" % v
	_light_mark_custom()


func _on_moon_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.moonlight_enabled = v
	_light_mark_custom()


func _on_moon_intensity_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.moonlight_intensity = v
	if is_instance_valid(_light_moon_intensity_value):
		_light_moon_intensity_value.text = "%.2f" % v
	_light_mark_custom()


func _on_moon_color_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.moonlight_color = c
	_light_mark_custom()


func _on_accent1_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.accent1_enabled = v
	_light_mark_custom()


func _on_accent1_intensity_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.accent1_intensity = v
	if _light_accent1_intensity_value != null:
		_light_accent1_intensity_value.text = "%.2f" % v
	_light_mark_custom()


func _on_accent1_color_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.accent1_color = c
	_light_mark_custom()


func _on_accent2_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.accent2_enabled = v
	_light_mark_custom()


func _on_accent2_intensity_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.accent2_intensity = v
	if _light_accent2_intensity_value != null:
		_light_accent2_intensity_value.text = "%.2f" % v
	_light_mark_custom()


func _on_accent2_color_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.accent2_color = c
	_light_mark_custom()


func _on_pp_vignette_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.pp_vignette_strength = v
	if is_instance_valid(_light_pp_vignette_value):
		_light_pp_vignette_value.text = "%.2f" % v
	_light_mark_custom()


func _on_pp_bloom_threshold_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.pp_bloom_threshold = v
	if is_instance_valid(_light_pp_bloom_threshold_value):
		_light_pp_bloom_threshold_value.text = "%.2f" % v
	_light_mark_custom()


func _on_selective_glow_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.selective_glow_strength = v
	if is_instance_valid(_light_selective_glow_value):
		_light_selective_glow_value.text = "%.2f" % v
	_light_mark_custom()
	_apply_render_config()


func _on_pp_bloom_strength_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.pp_bloom_strength = v
	if is_instance_valid(_light_pp_bloom_strength_value):
		_light_pp_bloom_strength_value.text = "%.2f" % v
	_light_mark_custom()


func _on_pp_outline_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.outline_strength = v
	if is_instance_valid(_light_pp_outline_value):
		_light_pp_outline_value.text = "%.2f" % v
	_light_mark_custom()


func _on_pp_dither_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.dither_strength = v
	if is_instance_valid(_light_pp_dither_value):
		_light_pp_dither_value.text = "%.2f" % v
	_light_mark_custom()


func _on_pp_crt_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.crt_strength = v
	if is_instance_valid(_light_pp_crt_value):
		_light_pp_crt_value.text = "%.2f" % v
	_light_mark_custom()


func _on_pp_vignette_falloff_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.pp_vignette_falloff = v
	if is_instance_valid(_light_pp_vignette_falloff_value):
		_light_pp_vignette_falloff_value.text = "%.2f" % v
	_light_mark_custom()


func _on_pp_region_dither_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.dither_region_aware = v
	_light_mark_custom()


func _on_pp_bank_lock_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.palette_bank_lock = v
	_light_mark_custom()


func _on_ambient_floor_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.ambient_floor = v
	if is_instance_valid(_light_ambient_floor_value):
		_light_ambient_floor_value.text = "%.2f" % v
	_light_mark_custom()


func _on_water_clarity_changed(v: float) -> void:
	if is_instance_valid(_light_clarity_value):
		_light_clarity_value.text = "%.2f" % v
	var cfg := _cfg()
	if cfg != null:
		cfg.set("water_clarity_bias", v)


func _on_water_wave_changed(v: float) -> void:
	if is_instance_valid(_light_wave_value):
		_light_wave_value.text = "%.2f" % v
	var cfg := _cfg()
	if cfg != null:
		cfg.set("water_wave_scale", v)


func _on_water_sparkle_changed(v: float) -> void:
	if is_instance_valid(_light_sparkle_value):
		_light_sparkle_value.text = "%.2f" % v
	var cfg := _cfg()
	if cfg != null:
		cfg.set("water_sparkle_scale", v)


func cfg_water_color(key: String) -> Color:
	var cfg := _cfg()
	if cfg == null:
		return Color(0.55, 0.78, 0.82)
	var got: Variant = cfg.get(key)
	if got is Color:
		return got
	return Color(0.55, 0.78, 0.82)


func _on_custom_water(color: Color, key: String) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	cfg.set(key, color)
	cfg.set("water_preset", "custom")
	_apply_render_config()


func _on_water_preset(id: String) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	cfg.set("water_preset", id)
	if cfg.has_method("save_to_disk") and not bool(cfg.get("capture_mode")):
		cfg.save_to_disk()
	if world != null and world.has_method("flush_chemistry_visuals"):
		world.flush_chemistry_visuals()


func _on_biolum_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.biolum_multiplier = v
	if is_instance_valid(_light_biolum_value):
		_light_biolum_value.text = "%.2f" % v
	_light_mark_custom()


func _on_caustic_strength_changed(v: float) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.caustic_intensity_user = v
	if is_instance_valid(_light_caustic_strength_value):
		_light_caustic_strength_value.text = "%.2f" % v
	_light_mark_custom()


func _on_tod_override_toggled(v: bool) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tod_use_overrides = v
	_light_mark_custom()


func _on_tod_dawn_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tod_dawn_color = c
	_light_mark_custom()


func _on_tod_day_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tod_day_color = c
	_light_mark_custom()


func _on_tod_dusk_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tod_dusk_color = c
	_light_mark_custom()


func _on_tod_night_changed(c: Color) -> void:
	var cfg := _cfg()
	if cfg != null:
		cfg.tod_night_color = c
	_light_mark_custom()


# Randomize button: picks a random non-custom preset, jitters its values
# ±15% to keep the result varied even when the user mashes the button.
func _on_lighting_randomize_pressed() -> void:
	var slugs: Array = TankConfig.LIGHTING_PRESETS.keys()
	if slugs.is_empty():
		return
	var pick: String = String(slugs[randi() % slugs.size()])
	# Apply through the same path as the dropdown so UI stays in sync, then
	# nudge a few key values for variety. Marking custom afterwards so the
	# dropdown reflects the manual tweak.
	var cfg := _cfg()
	if cfg == null:
		return
	_light_applying_preset = true
	if cfg.has_method("apply_lighting_preset"):
		cfg.apply_lighting_preset(pick)
	# Jitter a handful of numeric fields ±15% — bounded into legal ranges.
	cfg.global_intensity = clampf(float(cfg.global_intensity) * randf_range(0.85, 1.15), 0.0, 1.0)
	cfg.global_warmth = clampf(float(cfg.global_warmth) + randf_range(-0.12, 0.12), 0.0, 1.0)
	cfg.tank_fixture_intensity = clampf(
		float(cfg.tank_fixture_intensity) * randf_range(0.85, 1.15), 0.0, 1.5)
	cfg.sunset_drama = clampf(
		float(cfg.sunset_drama) * randf_range(0.85, 1.20), 0.0, 2.5)
	cfg.lighting_preset = "custom"  # randomized → no longer pure preset
	_pull_light_panel_values()
	_light_applying_preset = false


# Preset selector: writes the preset's values into TankConfig, then pulls
# them back into the UI so every slider/picker updates visually too. The
# _light_applying_preset guard prevents the slider change events from
# snapping the dropdown back to "Custom" mid-apply.
func _on_lighting_preset_selected(idx: int) -> void:
	if not is_instance_valid(_light_preset_option) \
			or idx < 0 or idx >= _light_preset_option.item_count:
		return
	var slug: String = String(_light_preset_option.get_item_metadata(idx))
	var cfg := _cfg()
	if cfg == null:
		return
	_light_applying_preset = true
	_note_light_edit()
	if cfg.has_method("apply_lighting_preset"):
		cfg.apply_lighting_preset(slug)
	else:
		cfg.lighting_preset = slug
	_pull_light_panel_values()
	_light_applying_preset = false


# ---- Focus / immersive mode ----
# Hides top HUD, bottom hints, mobile controls, and open panels so the tank
# fills the screen. Press H or the ⛶ button to toggle; a small pill restores UI.
# VISUAL_TRUTH_500 #395 — chrome crossfades instead of popping (reduced motion: instant).
func _fade_chrome_control(control: Control, show: bool, target_a: float) -> void:
	if not is_instance_valid(control):
		return
	if control.has_meta(&"chrome_fade"):
		var prev: Variant = control.get_meta(&"chrome_fade")
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
	if AccessibilityRuntime.reduced_motion_enabled():
		control.visible = show
		control.modulate.a = target_a if show else 0.0
		if not show:
			control.visible = false
		return
	var fading: Control = control
	var tw: Tween = fading.create_tween()
	fading.set_meta(&"chrome_fade", tw)
	if show:
		fading.visible = true
		fading.modulate.a = 0.0
		tw.tween_property(fading, "modulate:a", target_a, IMMERSIVE_CROSSFADE_S)
		return
	tw.tween_property(fading, "modulate:a", 0.0, IMMERSIVE_CROSSFADE_S)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(fading):
			return
		if fading.modulate.a > 0.05:
			return
		fading.visible = false)


func _add_immersive_toggle_button() -> void:
	if menu_button == null:
		return
	var hbox: Node = menu_button.get_parent()
	if hbox == null:
		return
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	PanelTheme.style_hud_toggle_button(btn)
	var edge: float = maxf(menu_button.custom_minimum_size.y, PanelTheme._button_min_height())
	btn.custom_minimum_size = Vector2(edge, edge)
	UiIcons.apply_rail_button(btn, "immersive", _is_mobile())
	btn.pressed.connect(_toggle_immersive_mode)
	hbox.add_child(btn)
	hbox.move_child(btn, menu_button.get_index() + 1)


func _toggle_immersive_mode() -> void:
	_immersive_mode = not _immersive_mode
	_apply_immersive_mode()


func _apply_immersive_mode_immediate() -> void:
	if top_hud != null:
		top_hud.visible = not _immersive_mode
		top_hud.modulate.a = 1.0
	if right_rail != null:
		right_rail.visible = not _immersive_mode
		right_rail.modulate.a = 1.0
	if controls_hint != null:
		controls_hint.visible = false
	if footer_hint_spacer != null:
		footer_hint_spacer.visible = not _immersive_mode
	if footer_bar != null:
		footer_bar.visible = true
	if _mobile_hud != null:
		if _mobile_hud.has_method("set_immersive_mode"):
			_mobile_hud.set_immersive_mode(_immersive_mode)
		_mobile_hud.visible = true
		_mobile_hud.modulate.a = 1.0
	if aquascape_palette != null:
		if _immersive_mode:
			aquascape_palette.visible = false
		elif _aquascape.is_active:
			aquascape_palette.visible = true
	_sync_aquascape_view_bar()
	if portal_container != null:
		if _immersive_mode:
			portal_container.visible = false
		elif _follow_mode != FollowMode.OFF:
			portal_container.visible = true
	if _immersive_mode:
		_close_panels_for_immersive()
	_ensure_immersive_exit_button()
	if _immersive_exit_btn != null:
		_immersive_exit_btn.visible = _immersive_mode
		_immersive_exit_btn.modulate.a = 1.0 if _immersive_mode else 0.0


func _apply_immersive_mode() -> void:
	if AccessibilityRuntime.reduced_motion_enabled():
		_apply_immersive_mode_immediate()
		return
	if _immersive_mode:
		_close_panels_for_immersive()
	_sync_aquascape_view_bar()
	if _mobile_hud != null:
		if _mobile_hud.has_method("set_immersive_mode"):
			_mobile_hud.set_immersive_mode(_immersive_mode)
		_mobile_hud.visible = true
	if footer_bar != null:
		footer_bar.visible = true
	if controls_hint != null:
		controls_hint.visible = false
	_ensure_immersive_exit_button()
	var chrome_on: bool = not _immersive_mode
	for node in [top_hud, right_rail, footer_hint_spacer, _mobile_hud]:
		if is_instance_valid(node) and node is Control:
			_fade_chrome_control(node as Control, chrome_on, 1.0)
	if aquascape_palette != null and is_instance_valid(aquascape_palette):
		var pal_on: bool = chrome_on and _aquascape.is_active
		_fade_chrome_control(aquascape_palette, pal_on, 1.0)
	if portal_container != null and is_instance_valid(portal_container):
		var portal_on: bool = chrome_on and _follow_mode != FollowMode.OFF
		_fade_chrome_control(portal_container, portal_on, 1.0)
	if _immersive_exit_btn != null:
		_fade_chrome_control(_immersive_exit_btn, _immersive_mode, 1.0)


func _close_panels_for_immersive() -> void:
	for panel in [
		settings_panel, render_panel, sound_panel, adopt_panel,
		library_panel, creature_creator_panel, _light_panel,
		_residents_panel, _mind_panel, _chronicle_panel,
	]:
		if panel != null and panel.visible:
			panel.visible = false
	if _camera_views_panel != null and PanelTheme.is_panel_open(_camera_views_panel):
		_close_camera_views_panel()
	if is_instance_valid(_light_btn):
		_sync_light_btn()


func _ensure_immersive_exit_button() -> void:
	if _immersive_exit_btn != null:
		return
	_immersive_exit_btn = Button.new()
	_immersive_exit_btn.name = "ImmersiveExit"
	_immersive_exit_btn.text = tr("Show UI  (H)")
	_immersive_exit_btn.tooltip_text = tr("Exit focus mode")
	_immersive_exit_btn.anchor_left = 0.0
	_immersive_exit_btn.anchor_top = 0.0
	_immersive_exit_btn.anchor_right = 0.0
	_immersive_exit_btn.anchor_bottom = 0.0
	_immersive_exit_btn.offset_left = 12.0
	_immersive_exit_btn.offset_top = 12.0
	_immersive_exit_btn.focus_mode = Control.FOCUS_NONE
	PanelTheme.style_hud_toggle_button(_immersive_exit_btn, false)
	_immersive_exit_btn.custom_minimum_size = Vector2(108, 36)
	_immersive_exit_btn.visible = false
	_immersive_exit_btn.pressed.connect(_toggle_immersive_mode)
	add_child(_immersive_exit_btn)


func _toggle_photo_mode() -> void:
	if _photo_framing:
		_exit_photo_mode()
	else:
		_enter_photo_mode()


func _enter_photo_mode() -> void:
	_clear_stuck_photo_look()
	if _immersive_mode:
		_immersive_mode = false
		_apply_immersive_mode()
	_close_panels_for_immersive()
	if _keeper_say_edit != null and is_instance_valid(_keeper_say_edit) \
			and _keeper_say_edit.has_focus():
		_keeper_say_edit.release_focus()
	if _onboarding != null and _onboarding.has_method("dismiss_nudge"):
		_onboarding.dismiss_nudge()
	_photo_framing = true
	if _sim != null and _sim.get("day_phase") != null:
		_photo_saved_phase = float(_sim.day_phase)
	if _sim != null:
		_photo_saved_scale = float(_sim.time_scale)
	if world != null:
		world.set_meta("photo_motes", true)
		world.set_meta("photo_hide_gear", true)
		if world.has_method("_apply_equipment_in_frame"):
			world._apply_equipment_in_frame()
	_set_post_uniform(_quantize_material(), &"photo_marks", 1.0)
	_photo_chrome_on = true
	_photo_mode_saved.clear()
	for control in _photo_chrome_nodes():
		if is_instance_valid(control):
			_photo_mode_saved.append({
				"node": weakref(control),
				"visible": control.visible,
				"alpha": control.modulate.a,
			})
			if control.visible:
				_fade_photo_control(control, false, 0.0)
			else:
				control.visible = false
	_ensure_photo_strip()
	_layout_photo_chrome()
	_set_photo_chrome(true)
	_sync_photo_strip_widgets()
	_sync_day_clock()
	_sync_photo_stamps()
	_sync_photo_grid()


func _photo_lens_toggle(param: StringName, amount: float) -> void:
	var mat: ShaderMaterial = _quantize_material()
	if mat == null:
		return
	var cur: float = float(mat.get_shader_parameter(param))
	_set_post_uniform(mat, param, 0.0 if cur > 0.01 else amount)


func _exit_photo_mode() -> void:
	_photo_framing = false
	_close_photo_album()
	_photo_restore_after_shot()
	if world != null and world.has_method("clear_patina_preview"):
		world.clear_patina_preview()
	if world != null:
		world.set_meta("photo_motes", false)
		world.set_meta("photo_hide_gear", false)
		if world.has_method("_apply_equipment_in_frame"):
			world._apply_equipment_in_frame()
	_set_post_uniform(_quantize_material(), &"photo_marks", 0.0)
	_set_post_uniform(_quantize_material(), &"tilt_shift", 0.0)
	_set_post_uniform(_quantize_material(), &"photo_fringe", 0.0)
	_sync_photo_stamps()
	_sync_photo_grid()
	if world != null:
		var room_back: Node = world.get_node_or_null("RoomEnvironment")
		if room_back is Node3D:
			(room_back as Node3D).visible = true
		if world.has_method("apply_particle_budget"):
			var back_cfg := _cfg()
			var speck: float = 1.0 if back_cfg == null else float(back_cfg.get("particle_scale"))
			world.apply_particle_budget(speck)
	for saved in _photo_mode_saved:
		var control: Control = saved.node.get_ref() as Control
		if is_instance_valid(control):
			var back_a: float = float(saved.get("alpha", control.modulate.a))
			if bool(saved.visible):
				_fade_photo_control(control, true, back_a)
			else:
				control.visible = false
				control.modulate.a = back_a
	_photo_mode_saved.clear()
	_set_photo_chrome(false)
	if _photo_strip != null:
		_photo_strip.visible = false
	if _photo_reveal != null:
		_photo_reveal.visible = false
	_clear_stuck_photo_look()


func _photo_chrome_nodes() -> Array:
	return [
		top_hud, right_rail, footer_bar, _mobile_hud, _rail_flyout,
		_notifications_toast_layer, _feed_toast_panel, _immersive_exit_btn,
		portal_container, _follow_thought_strip, _onboarding, _cycle_banner,
		aquascape_palette, controls_hint, _status_toast, _discovery_toast,
		_day_clock,
	]


func _set_photo_chrome(on: bool) -> void:
	_photo_chrome_on = on and _photo_framing
	if _photo_strip != null:
		_photo_strip.visible = _photo_chrome_on
	if _photo_reveal != null:
		_photo_reveal.visible = _photo_framing and not _photo_chrome_on
	if _photo_chrome_on:
		_sync_day_clock()


func _restore_photo_chrome_after_shot() -> void:
	if not _photo_framing:
		return
	_set_photo_chrome(_photo_shot_restore_chrome)


func _photo_shutter() -> void:
	_photo_shot_restore_chrome = _photo_chrome_on
	_take_photo()


func _ensure_photo_strip() -> void:
	if _photo_strip != null and is_instance_valid(_photo_strip):
		_sync_photo_strip_widgets()
		return
	_photo_strip = PanelTheme.panel_card("")
	_photo_strip.name = "PhotoStrip"
	_photo_strip.visible = false
	_photo_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	_photo_strip.z_index = 80
	add_child(_photo_strip)
	var box := PanelTheme.panel_card_body(_photo_strip)
	box.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	_photo_clock = _DayTimeline.new()
	_photo_clock.custom_minimum_size = Vector2(300, 36)
	_photo_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_photo_clock)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var shutter := PanelTheme.make_primary_button("Shutter")
	shutter.tooltip_text = tr("Save this frame")
	shutter.pressed.connect(_photo_shutter)
	row.add_child(shutter)
	var hide_btn := PanelTheme.make_secondary_button("Hide")
	hide_btn.tooltip_text = tr("Hide these controls")
	hide_btn.pressed.connect(func() -> void: _set_photo_chrome(false))
	row.add_child(hide_btn)
	# Scroll the denser controls so Done/Hide/Shutter stay pinned and reachable.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var tools := VBoxContainer.new()
	tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_theme_constant_override("separation", PanelTheme.SPACE_2)
	scroll.add_child(tools)
	var age_row := HBoxContainer.new()
	age_row.add_theme_constant_override("separation", 6)
	tools.add_child(age_row)
	var age_label := Label.new()
	age_label.text = tr("Age")
	PanelTheme.as_mono(age_label, PanelTheme.SIZE_CAPTION)
	age_row.add_child(age_label)
	var age_slider := HSlider.new()
	age_slider.min_value = 0.0
	age_slider.max_value = 90.0
	age_slider.step = 1.0
	age_slider.value = 0.0
	age_slider.custom_minimum_size = Vector2(160, 0)
	age_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	age_slider.tooltip_text = tr("Preview the scape after this many days of patina")
	age_slider.value_changed.connect(func(v: float) -> void:
		if world != null and world.has_method("preview_patina_days"):
			world.preview_patina_days(v))
	age_row.add_child(age_slider)
	var lens_row := HBoxContainer.new()
	lens_row.add_theme_constant_override("separation", 6)
	tools.add_child(lens_row)
	var aperture_label := Label.new()
	aperture_label.text = _PhotoLens.fstop_label(_photo_fstop)
	PanelTheme.as_mono(aperture_label, PanelTheme.SIZE_CAPTION)
	lens_row.add_child(aperture_label)
	_photo_aperture_label = aperture_label
	var aperture := HSlider.new()
	aperture.min_value = 1.4
	aperture.max_value = 16.0
	aperture.step = 0.1
	aperture.value = _photo_fstop
	aperture.custom_minimum_size = Vector2(120, 0)
	aperture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aperture.tooltip_text = tr("Aperture. Wider is a shallower focus.")
	aperture.value_changed.connect(func(v: float) -> void:
		_photo_fstop = v
		aperture_label.text = _PhotoLens.fstop_label(v)
		var cfg_a := _cfg()
		if cfg_a != null:
			cfg_a.set("photo_macro_mode", _PhotoLens.is_wide(v)))
	lens_row.add_child(aperture)
	_photo_aperture = aperture
	var hand := CheckBox.new()
	hand.text = tr("Hand")
	hand.tooltip_text = tr("A little handheld drift")
	hand.toggled.connect(func(on: bool) -> void:
		var cfg_h := _cfg()
		if cfg_h != null:
			cfg_h.set("photo_handheld", on))
	lens_row.add_child(hand)
	_photo_hand_check = hand
	var roll := HSlider.new()
	roll.min_value = -3.0
	roll.max_value = 3.0
	roll.step = 0.1
	roll.value = 0.0
	roll.custom_minimum_size = Vector2(80, 0)
	roll.tooltip_text = tr("Horizon roll, in degrees")
	roll.value_changed.connect(func(v: float) -> void:
		var cfg_r := _cfg()
		if cfg_r != null:
			cfg_r.set("photo_horizon_roll_deg", v))
	lens_row.add_child(roll)
	_photo_roll = roll
	var grade_row := HBoxContainer.new()
	grade_row.add_theme_constant_override("separation", 4)
	tools.add_child(grade_row)
	for grade_name in ["Natural", "Vivid", "Soft", "Mono", "Warm"]:
		var grade_id: String = String(grade_name).to_lower()
		if grade_id == "warm":
			grade_id = "warm"
		var grade_btn := PanelTheme.make_secondary_button(grade_name)
		grade_btn.pressed.connect(_apply_photo_grade.bind(grade_id))
		grade_row.add_child(grade_btn)
	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 4)
	tools.add_child(tool_row)
	var pause_btn := CheckBox.new()
	pause_btn.text = tr("Pause")
	pause_btn.toggled.connect(_photo_set_paused)
	tool_row.add_child(pause_btn)
	var measure_btn := CheckBox.new()
	measure_btn.text = tr("Measure")
	measure_btn.tooltip_text = tr("On the cyanotype look, draw the tank's size in litres")
	measure_btn.toggled.connect(func(on: bool) -> void:
		_photo_measure = on
		_sync_photo_stamps())
	tool_row.add_child(measure_btn)
	var label_btn := CheckBox.new()
	label_btn.text = tr("Labels")
	label_btn.tooltip_text = tr("On the cyanotype look, name the three largest fish")
	label_btn.toggled.connect(func(on: bool) -> void:
		_photo_labels = on
		_sync_photo_stamps())
	tool_row.add_child(label_btn)
	var grid_btn := CheckBox.new()
	grid_btn.text = tr("Grid")
	grid_btn.tooltip_text = tr(
		"Pixel grid at 4× scale · hold Shift while checking for thirds / golden guides")
	grid_btn.toggled.connect(func(on: bool) -> void:
		if on and Input.is_key_pressed(KEY_SHIFT):
			_photo_grid_mode = (_photo_grid_mode + 1) % 3
		elif on:
			_photo_grid_mode = 0
		_photo_grid = on
		_sync_photo_grid())
	tool_row.add_child(grid_btn)
	var palette_btn := PanelTheme.make_secondary_button("Palette")
	palette_btn.tooltip_text = tr("Make a palette from this frame")
	palette_btn.pressed.connect(_save_frame_palette)
	tool_row.add_child(palette_btn)
	var step_btn := PanelTheme.make_secondary_button("Step")
	step_btn.tooltip_text = tr("Advance the tank one moment")
	step_btn.pressed.connect(_photo_step_frame)
	tool_row.add_child(step_btn)
	var pose_btn := PanelTheme.make_secondary_button("Pose")
	pose_btn.tooltip_text = tr("Turn the nearest fish broadside")
	pose_btn.pressed.connect(_photo_pose_nudge)
	tool_row.add_child(pose_btn)
	var gear_btn := CheckBox.new()
	gear_btn.text = tr("Gear")
	# Enter photo mode hides gear; checked means show (same polarity as Room/Specks).
	gear_btn.button_pressed = false
	gear_btn.toggled.connect(func(on: bool) -> void:
		if world != null:
			world.set_meta("photo_hide_gear", not on)
			if world.has_method("_apply_equipment_in_frame"):
				world._apply_equipment_in_frame())
	tool_row.add_child(gear_btn)
	_photo_gear_check = gear_btn
	var room_btn := CheckBox.new()
	room_btn.text = tr("Room")
	room_btn.button_pressed = true
	room_btn.toggled.connect(func(on: bool) -> void:
		if world == null:
			return
		var room_node: Node = world.get_node_or_null("RoomEnvironment")
		if room_node is Node3D:
			(room_node as Node3D).visible = on)
	tool_row.add_child(room_btn)
	var hud_btn := CheckBox.new()
	hud_btn.text = tr("HUD")
	hud_btn.button_pressed = false
	hud_btn.toggled.connect(func(on: bool) -> void:
		_set_hud_visible_for_photo(on, true))
	tool_row.add_child(hud_btn)
	var speck_btn := CheckBox.new()
	speck_btn.text = tr("Specks")
	speck_btn.button_pressed = true
	speck_btn.toggled.connect(func(on: bool) -> void:
		if world == null or not world.has_method("apply_particle_budget"):
			return
		var speck_cfg := _cfg()
		var speck_scale: float = 1.0 if speck_cfg == null else float(speck_cfg.get("particle_scale"))
		world.apply_particle_budget(speck_scale if on else 0.0))
	tool_row.add_child(speck_btn)
	var mini_btn := PanelTheme.make_secondary_button("Miniature")
	mini_btn.tooltip_text = tr("A sharp band with a soft top and bottom")
	mini_btn.pressed.connect(func() -> void:
		_photo_lens_toggle(&"tilt_shift", 0.85))
	tool_row.add_child(mini_btn)
	var fringe_btn := PanelTheme.make_secondary_button("Fringe")
	fringe_btn.tooltip_text = tr("A one-pixel colour fringe in the corners")
	fringe_btn.pressed.connect(func() -> void:
		_photo_lens_toggle(&"photo_fringe", 1.0))
	tool_row.add_child(fringe_btn)
	var hi_btn := PanelTheme.make_secondary_button("2×")
	hi_btn.tooltip_text = tr("Save this frame at double resolution")
	hi_btn.pressed.connect(func() -> void: _request_photo_readback(2))
	tool_row.add_child(hi_btn)
	var rec_btn := PanelTheme.make_secondary_button("5s")
	rec_btn.tooltip_text = tr("Record five seconds of numbered frames")
	rec_btn.pressed.connect(_record_five_seconds)
	tool_row.add_child(rec_btn)
	var sign_btn := PanelTheme.make_secondary_button("Signature")
	sign_btn.pressed.connect(_take_signature_shot)
	tool_row.add_child(sign_btn)
	var album_btn := PanelTheme.make_secondary_button("Album")
	album_btn.tooltip_text = tr("Photos saved from this tank")
	album_btn.pressed.connect(_open_photo_album)
	tool_row.add_child(album_btn)
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 6)
	tools.add_child(time_row)
	var time_label := Label.new()
	time_label.text = tr("Time")
	PanelTheme.as_mono(time_label, PanelTheme.SIZE_CAPTION)
	time_row.add_child(time_label)
	var time_slider := HSlider.new()
	time_slider.min_value = 0.0
	time_slider.max_value = 1.0
	time_slider.step = 0.01
	time_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_slider.value_changed.connect(_photo_scrub_phase)
	time_row.add_child(time_slider)
	var exp_slider := HSlider.new()
	exp_slider.min_value = -1.0
	exp_slider.max_value = 1.0
	exp_slider.step = 0.1
	exp_slider.tooltip_text = tr("Exposure, in stops")
	exp_slider.value_changed.connect(_photo_set_exposure)
	time_row.add_child(exp_slider)
	var light_slider := HSlider.new()
	light_slider.min_value = 0.0
	light_slider.max_value = 1.0
	light_slider.step = 0.01
	light_slider.tooltip_text = tr("Light yaw")
	light_slider.value_changed.connect(func(v: float) -> void:
		var cfg_l := _cfg()
		if cfg_l != null and cfg_l.get("light_yaw") != null:
			cfg_l.light_yaw = v)
	time_row.add_child(light_slider)
	var aspect_row := HBoxContainer.new()
	aspect_row.add_theme_constant_override("separation", 4)
	tools.add_child(aspect_row)
	for crop_mode in _PhotoMode.CROP_GUIDE_MODES:
		var crop_label: String = "Off" if crop_mode == _PhotoMode.CROP_GUIDE_OFF else crop_mode
		var crop_btn := PanelTheme.make_secondary_button(crop_label)
		if crop_mode == "2.35:1":
			crop_btn.tooltip_text = tr("Cinema bars — room-wall gutters, not black")
		else:
			crop_btn.tooltip_text = tr("Crop guide preview before export")
		crop_btn.pressed.connect(_photo_set_crop_guide.bind(crop_mode))
		aspect_row.add_child(crop_btn)
	var done := PanelTheme.make_secondary_button("Done")
	done.tooltip_text = tr("Leave photo mode")
	done.pressed.connect(_exit_photo_mode)
	row.add_child(done)
	_photo_reveal = Button.new()
	_photo_reveal.name = "PhotoReveal"
	_photo_reveal.visible = false
	_photo_reveal.focus_mode = Control.FOCUS_NONE
	_photo_reveal.z_index = 80
	_photo_reveal.tooltip_text = tr("Show photo controls")
	PanelTheme.style_hud_toggle_button(_photo_reveal)
	UiIcons.apply_rail_button(_photo_reveal, "photo", true)
	_photo_reveal.pressed.connect(func() -> void: _set_photo_chrome(true))
	add_child(_photo_reveal)
	_sync_photo_strip_widgets()


func _sync_photo_strip_widgets() -> void:
	var cfg := _cfg()
	if _photo_hand_check != null and is_instance_valid(_photo_hand_check):
		var hand_on: bool = false if cfg == null else bool(cfg.get("photo_handheld"))
		_photo_hand_check.set_pressed_no_signal(hand_on)
	if _photo_aperture != null and is_instance_valid(_photo_aperture):
		_photo_aperture.set_value_no_signal(_photo_fstop)
		if _photo_aperture_label != null and is_instance_valid(_photo_aperture_label):
			_photo_aperture_label.text = _PhotoLens.fstop_label(_photo_fstop)
	if _photo_roll != null and is_instance_valid(_photo_roll):
		var roll_v: float = 0.0 if cfg == null else float(cfg.get("photo_horizon_roll_deg"))
		_photo_roll.set_value_no_signal(roll_v)
	if _photo_gear_check != null and is_instance_valid(_photo_gear_check):
		var hide_gear: bool = true
		if world != null and world.has_meta("photo_hide_gear"):
			hide_gear = bool(world.get_meta("photo_hide_gear"))
		_photo_gear_check.set_pressed_no_signal(not hide_gear)


func _photo_restore_after_shot() -> void:
	if _sim != null and _photo_saved_phase >= 0.0 and _sim.get("day_phase") != null:
		_sim.day_phase = _photo_saved_phase
	_photo_saved_phase = -1.0
	if _sim != null and _photo_saved_scale >= 0.0:
		_sim.time_scale = _photo_saved_scale
	_photo_saved_scale = -1.0
	_photo_paused = false
	_photo_exposure = 0.0
	_photo_crop_guide = _PhotoMode.CROP_GUIDE_OFF
	_set_photo_letterbox(false)
	if _follow_cam_attr != null:
		_follow_cam_attr.exposure_sensitivity = 100.0


func _apply_photo_grade(id: String) -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var values: Dictionary = _PhotoLens.grade(id)
	for key in values.keys():
		cfg.set(String(key), values[key])


func _photo_set_exposure(stops: float) -> void:
	_photo_exposure = clampf(stops, -1.0, 1.0)
	if _follow_cam_attr == null:
		_follow_cam_attr = CameraAttributesPractical.new()
	if camera != null:
		camera.attributes = _follow_cam_attr
	_follow_cam_attr.exposure_sensitivity = _PhotoLens.exposure_sensitivity(_photo_exposure)


func _photo_scrub_phase(phase: float) -> void:
	if _sim != null and _sim.get("day_phase") != null:
		_sim.day_phase = clampf(phase, 0.0, 1.0)


func _photo_set_paused(on: bool) -> void:
	if _sim == null:
		return
	_photo_paused = on
	_sim.time_scale = 0.0 if on else maxf(_photo_saved_scale, 1.0)


func _photo_step_frame() -> void:
	if _sim == null:
		return
	_photo_paused = true
	_sim.time_scale = 1.0
	_photo_step_frames = 1


func _photo_pose_nudge() -> void:
	if camera == null or _sim == null:
		return
	var best: Node3D = null
	var best_d: float = INF
	for f in _sim.fish:
		if not is_instance_valid(f):
			continue
		var d: float = camera.global_position.distance_squared_to(f.global_position)
		if d < best_d:
			best_d = d
			best = f
	if best == null:
		return
	var side: Vector3 = camera.global_basis.x
	side.y = 0.0
	if side.length_squared() < 0.0001:
		return
	best.set("heading", side.normalized())


func _photo_set_crop_guide(mode: String) -> void:
	_photo_crop_guide = String(mode)
	if _PhotoMode.aspect_for_crop_guide(_photo_crop_guide) <= 0.01:
		_set_photo_letterbox(false)
		return
	_set_photo_letterbox(true)


func _photo_pick_focus(screen_pos: Vector2) -> void:
	if camera == null:
		return
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var hit: Vector3 = origin + dir * 4.0
	if _sim != null:
		var best_d: float = 4.0
		for f in _sim.fish:
			if not is_instance_valid(f):
				continue
			var along: float = (f.global_position - origin).dot(dir)
			if along < 0.3:
				continue
			var closest: Vector3 = origin + dir * along
			var miss: float = closest.distance_to(f.global_position)
			if miss < 0.8 and along < best_d:
				best_d = along
				hit = f.global_position
	_photo_focus_dist = camera.global_position.distance_to(hit)


func _layout_photo_chrome() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if _photo_strip != null:
		var w: float = minf(420.0, maxf(280.0, vp.x - 24.0))
		_photo_strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_photo_strip.offset_left = (vp.x - w) * 0.5
		_photo_strip.offset_right = _photo_strip.offset_left + w
		_photo_strip.offset_bottom = vp.y - 18.0
		# Pin Done/Hide/Shutter; scroll the rest. ~half viewport, never the old 108px clip.
		var strip_h: float = minf(300.0, maxf(168.0, vp.y * 0.48))
		_photo_strip.offset_top = _photo_strip.offset_bottom - strip_h
		_photo_strip.clip_contents = true
	if _photo_reveal != null:
		_photo_reveal.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_photo_reveal.offset_left = vp.x * 0.5 - 22.0
		_photo_reveal.offset_right = vp.x * 0.5 + 22.0
		_photo_reveal.offset_bottom = vp.y - 18.0
		_photo_reveal.offset_top = _photo_reveal.offset_bottom - 44.0


func _ensure_day_clock() -> void:
	if _day_clock != null and is_instance_valid(_day_clock):
		return
	if top_hud == null:
		return
	_day_clock = _DayTimeline.new()
	_day_clock.name = "DayClock"
	_day_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_day_clock.z_index = 3
	top_hud.add_child(_day_clock)


func _sync_day_clock() -> void:
	var phase: float = 0.25
	var text: String = ""
	if _sim != null and is_instance_valid(_sim) and _sim.get("day_phase") != null:
		phase = float(_sim.day_phase)
		var day_name: String = ""
		if _sim.has_method("sim_day_label"):
			day_name = String(_sim.sim_day_label())
		var phase_name: String = _day_label(phase)
		text = phase_name if day_name == "" else "%s · %s" % [day_name, phase_name]
	if _day_clock != null and is_instance_valid(_day_clock) and _day_clock.has_method("set_clock"):
		_day_clock.call("set_clock", phase, text)
	if _photo_clock != null and is_instance_valid(_photo_clock) and _photo_clock.has_method("set_clock"):
		_photo_clock.call("set_clock", phase, text)
	if _photo_framing or (_aquascape != null and _aquascape.is_active):
		if _follow_thought_strip != null and is_instance_valid(_follow_thought_strip):
			_follow_thought_strip.visible = false
		if _onboarding != null:
			var nudge: Variant = _onboarding.get("_nudge_panel")
			if is_instance_valid(nudge) and nudge is Control:
				(nudge as Control).visible = false


# ---- Back-to-menu navigation ----
# The Menu button (top-left of main.tscn) saves the active tank and
# transitions back to the tank picker. Also bound to Android's back button
# via NOTIFICATION_WM_GO_BACK_REQUEST in _notification.
func _on_back_to_menu() -> void:
	if _showreel_presenting or ShowreelTour.is_active():
		_exit_showreel()
		return
	_remember_moment_before()
	if _save_restored:
		await _save_active_tank_with_thumbnail()
	_haptic(15)
	if display != null and not AccessibilityRuntime.reduced_motion_enabled():
		display.pivot_offset = display.size * 0.5
		var shrink := create_tween()
		shrink.tween_property(display, "scale", Vector2(0.16, 0.16), 0.35)
		shrink.parallel().tween_property(display, "modulate:a", 0.0, 0.35)
		await shrink.finished
	var wipe := ColorRect.new()
	wipe.color = Color(0.12, 0.42, 0.5, 0.0)
	wipe.set_anchors_preset(Control.PRESET_FULL_RECT)
	wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wipe)
	var wash := create_tween()
	var wash_s: float = 0.15 if AccessibilityRuntime.reduced_motion_enabled() else 0.4
	wash.tween_property(wipe, "color:a", 1.0, wash_s)
	await wash.finished
	get_tree().change_scene_to_file("res://tank_menu.tscn")


# ---- Tank save / load orchestration ----
# main.gd owns the file-level save/load because it has the SimDriver ref +
# the aquascape voxel array. SimDriver covers everything sim-side; this
# wrapper combines its dict with aquascape data, atomically writes JSON,
# captures a thumbnail, and updates per-slot meta.

# Periodic autosave cadence. 5 minutes of real time between disk writes —
# frequent enough that a phone OS kill rarely loses more than a few minutes
# of progress, infrequent enough that the cost is negligible.
const AUTOSAVE_INTERVAL_S: float = 300.0
var _autosave_accum: float = 0.0
# GPU readback guard — synchronous get_image() on macOS often trips
# "timeout waiting for fence" if we read while the viewport is still drawing.
var _thumbnail_pending_path: String = ""
var _thumbnail_first_saved: bool = false
var _thumbnail_settle_s: float = 0.0
var _viewport_capture_busy: bool = false
var _last_viewport_capture_frame: int = -9999
const VIEWPORT_CAPTURE_FRAME_GAP: int = 45
# True once we've successfully restored state (or determined there's nothing
# to restore). Guards against running load_state twice.
var _save_restore_blocked: bool = false
var _save_restored: bool = false
# Sticky last-running time_scale: when the user pauses for aquascape or
# manually, we save the previous non-zero value so the next session opens
# at the speed they were playing at — not paused.
var _save_pending_time_scale: float = 1.0


func _try_load_saved_state() -> void:
	SaveManager.try_load(self, _sim, world, _aquascape, &"_save_restored")
	if _sim != null and _sim.has_method("reset_make_it_there_session"):
		_sim.reset_make_it_there_session()
	_sync_speed_hud()
	# After night-watch away recap may have claimed the return ceremony.
	_flush_return_welcome_if_needed()


# Snapshot the world to disk. Called by:
#   - the 5-minute periodic autosave
#   - app focus-out (NOTIFICATION_APPLICATION_FOCUS_OUT)
#   - the back-to-menu button
#   - clean app quit
# Skip if we're in the middle of aquascape mode (time_scale=0 from that path
# would freeze the session at "paused" forever).
func is_save_restore_blocked() -> bool:
	return _save_restore_blocked


func save_active_tank(skip_thumbnail: bool = false) -> void:
	if _save_restore_blocked:
		return
	_save_pending_time_scale = SaveManager.save_active(
		self, _sim, world, _aquascape, _save_pending_time_scale, skip_thumbnail)


# Write state + block until the menu-card thumbnail is on disk.
func _save_active_tank_with_thumbnail() -> void:
	if _save_restore_blocked:
		return
	if _cfg() != null and bool(_cfg().get("capture_mode")):
		return
	save_active_tank(true)
	var saves := AppServices.tank_saves()
	if saves == null:
		return
	await _capture_thumbnail_to_path(saves.thumbnail_path(int(saves.active_slot)))


func _save_thumbnail(path: String) -> void:
	if _save_restore_blocked:
		return
	if _cfg() != null and bool(_cfg().get("capture_mode")):
		return
	# Coalesce requests; a photo/timelapse readback must not lose this save.
	_thumbnail_pending_path = path


func _tick_shelf_thumbnail(dt: float) -> void:
	if _save_restore_blocked:
		_thumbnail_pending_path = ""
		return
	if _thumbnail_first_saved and _thumbnail_pending_path.is_empty():
		return
	if DisplayServer.get_name() == "headless" or not _save_restored:
		return
	if _cfg() != null and bool(_cfg().get("capture_mode")):
		return
	if world == null or not bool(world.get("build_complete")):
		return
	if not _thumbnail_first_saved:
		_thumbnail_settle_s += dt
		if _thumbnail_settle_s >= 2.0:
			var saves := AppServices.tank_saves()
			if saves != null:
				_save_thumbnail(saves.thumbnail_path(int(saves.active_slot)))
			_thumbnail_first_saved = true
	if not _thumbnail_pending_path.is_empty():
		_request_viewport_image(_finish_save_thumbnail.bind(_thumbnail_pending_path), true)


func _capture_thumbnail_to_path(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if sub_viewport == null or not is_instance_valid(sub_viewport):
		return
	# Hero composition for shelf thumbnails (#199).
	var saved_cam := {
		"target": target, "radius": radius, "yaw": yaw, "pitch": pitch,
	}
	var hero: Dictionary = _default_camera_for_tank()
	target = hero["target"]
	radius = clampf(float(hero["radius"]), MIN_RADIUS, MAX_RADIUS)
	yaw = float(hero["yaw"])
	pitch = float(hero["pitch"])
	_apply_camera()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = null
	var source: SubViewport = _post_viewport if is_instance_valid(_post_viewport) else sub_viewport
	var tex: ViewportTexture = source.get_texture()
	if tex != null:
		img = tex.get_image()
	target = saved_cam["target"]
	radius = float(saved_cam["radius"])
	yaw = float(saved_cam["yaw"])
	pitch = float(saved_cam["pitch"])
	_apply_camera()
	if img != null and img.get_width() > 0 and img.get_height() > 0:
		_finish_save_thumbnail(img, path)
	else:
		push_warning("[walstad_loom] thumbnail capture failed for %s" % path)


func _finish_save_thumbnail(img: Image, path: String) -> void:
	if _save_restore_blocked:
		return
	var err: Error = preload("res://scripts/tank_thumbnail.gd").save_image(img, path)
	if err == OK:
		if _thumbnail_pending_path == path:
			_thumbnail_pending_path = ""
	else:
		# Keep the last good photo and retry on the next normal autosave.
		if _thumbnail_pending_path == path:
			_thumbnail_pending_path = ""
		push_warning("[walstad_loom] thumbnail save failed at %s: err %d" % [path, err])


# The save parsed fine but this build cannot open it — almost always a
# newer-format save opened by an older build (BROAD_DIRECTIONS #4).
# Deliberately NOT the corruption prompt: the file is intact, and offering
# "start fresh" here would destroy a good tank that a game update would open.
func _show_incompatible_save_prompt(_state_path: String, mig: Dictionary) -> void:
	_save_restore_blocked = true
	var dialog := AcceptDialog.new()
	dialog.title = "Cannot open tank"
	if mig.get("refused") == "future":
		dialog.title = "Save format too new"
	dialog.dialog_text = String(mig.get("reason", "This tank's save cannot be opened."))
	if String(mig.get("refused", "")) == "future":
		# No destructive option: the tank is recoverable by updating.
		dialog.dialog_text += "\n\nThe tank has been left untouched."
	dialog.ok_button_text = "Back to tanks"
	add_child(dialog)
	dialog.confirmed.connect(_on_back_to_menu)
	dialog.canceled.connect(_on_back_to_menu)
	dialog.popup_centered()


# Show a modal prompt offering to start fresh or attempt the .bak file. Only
# fires when state.json existed but failed to parse — corruption.
func _show_corrupt_save_prompt(state_path: String) -> void:
	_save_restore_blocked = true
	var saves := AppServices.tank_saves()
	var bak_path: String = saves.recovery_path(state_path) if saves != null else ""
	var dialog := AcceptDialog.new()
	dialog.title = "Save file problem"
	dialog.ok_button_text = "Back to tanks"
	dialog.dialog_text = "This tank's save file cannot be read. It has been left untouched."
	if not bak_path.is_empty():
		if bak_path == state_path + ".bak":
			dialog.dialog_text += "\nA backup is available."
		else:
			dialog.dialog_text += "\nThe latest backup is unavailable. You can restore an older backup."
		dialog.add_button("Restore from backup", true, "restore_bak")
	dialog.add_button("Start fresh", false, "start_fresh")
	add_child(dialog)
	dialog.custom_action.connect(_handle_corrupt_save_action.bind(dialog, bak_path))
	dialog.confirmed.connect(_on_back_to_menu)
	dialog.canceled.connect(_on_back_to_menu)
	dialog.popup_centered()


func _handle_corrupt_save_action(action: StringName, dialog: AcceptDialog, bak_path: String) -> void:
	var saves := AppServices.tank_saves()
	if String(action) == "restore_bak":
		var d: Dictionary = saves.recovery_snapshot(bak_path) if saves != null else {}
		if d.is_empty() or _sim == null:
			dialog.dialog_text = "The backup could not be restored. Your files have been left untouched."
			return
		d = SaveRepair.sanitize(d)
		_sim.load_state(d)
		preload("res://scripts/tank_chronicle.gd").load_for(_sim, d)
		if d.has("terrain") and world != null and world.has_method("terrain_apply_save_dict"):
			world.terrain_apply_save_dict(d["terrain"])
			if _sim.has_method("clamp_loaded_entities"):
				_sim.clamp_loaded_entities()
		if d.has("aquascape"):
			_restore_aquascape(d["aquascape"])
		restore_follow_from_save(d)
	elif String(action) == "start_fresh":
		if saves == null:
			return
		if not saves.clear_active_state():
			dialog.dialog_text = "Could not archive all save files. Your current save is still in place."
			return
	else:
		return
	_save_restore_blocked = false
	_thumbnail_first_saved = false
	_thumbnail_settle_s = 0.0
	save_active_tank()
	dialog.queue_free()


# ---- App-lifecycle: pause sim when backgrounded ----
# Android (and other mobile OSes) keep the process running when the user
# switches away, which means the sim would tick the whole time and drain
# battery. We freeze time_scale on FOCUS_OUT and restore it on FOCUS_IN. The
# pause is best-effort: if some other code (manual pause, aquascape) already
# zeroed time_scale we leave it alone so we don't accidentally un-pause.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		# APPLICATION_PAUSED is the Android lifecycle event that fires when
		# the activity is moved to onPause (full backgrounding). FOCUS_OUT
		# fires on overlays / lock screen too. We treat all three the same:
		# stop ticking the sim so the device can sleep its CPU/GPU.
		_on_focus_out()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_IN \
			or what == NOTIFICATION_APPLICATION_RESUMED:
		_on_focus_in()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_persist_last_quit_unix()
		if _save_restored:
			save_active_tank(true)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android system back button. Save and pop to the tank menu rather
		# than letting the OS kill the activity outright.
		_on_back_to_menu()


func _reset_transient_input_state() -> void:
	_orbiting = false
	_suppress_drag_until_release = true
	_shift_startle_armed = false
	_press_skip_feed = false
	_sprinkling = false
	_sprinkle_held = 0.0
	_drag_mode = ""
	_drag_button = 0
	_drag_committed = false
	_drag_total = 0.0
	_touches.clear()
	_touch_prev.clear()
	_touch_active = false
	_pinch_distance = 0.0
	_pinch_angle = 0.0
	_edge_swipe_active = false
	_zoom_budget = 0.0
	_cam_spin_yaw = 0.0
	_cam_spin_pitch = 0.0
	_cam_zoom_vel = 0.0
	_key_was_pressed.clear()
	if _light_drag_kind != LightHandle.NONE:
		_cancel_light_drag()
	if _aquascape != null:
		_aquascape.end_stroke()
		_aquascape.end_drag()


func _on_focus_out() -> void:
	# Release any in-flight drag, touch, or zoom coast so alt-tabbing / OS
	# gestures never leave the camera orbiting or touch-locked on resume.
	_reset_transient_input_state()
	# Remember when the user left so we can show a welcome-back toast on
	# resume. Done on focus-out (rather than only on exit) because Android
	# rarely sends a clean exit notification.
	_persist_last_quit_unix()
	# Snapshot tank state to disk. Best-effort — if it fails, we still want
	# the lifecycle hooks to continue.
	if _save_restored:
		save_active_tank(true)
	if _sim == null:
		return
	if _sim.has_method("on_player_focus_out"):
		_sim.on_player_focus_out()
	# Only freeze if the sim is currently running; if it was already paused
	# don't store 0 as the "saved" value — we'd unpause on resume.
	var ts: float = float(_sim.time_scale)
	if ts > 0.0:
		_focus_saved_time_scale = ts
		_sim.time_scale = 0.0
		_focus_paused = true
		_sync_viewport_update_mode(_aquascape.is_active)
		_sync_speed_hud()


func _on_focus_in() -> void:
	if _sim == null or not _focus_paused:
		pass
	else:
		_sim.time_scale = _focus_saved_time_scale
		_focus_paused = false
		_sync_viewport_update_mode(_aquascape.is_active)
		_sync_speed_hud()
	if _sim != null and _sim.has_method("on_player_focus_in"):
		_sim.on_player_focus_in()


func _persist_last_quit_unix() -> void:
	if _save_restore_blocked:
		return
	var cfg := _cfg()
	if cfg == null:
		return
	cfg.last_quit_unix = int(Time.get_unix_time_from_system())
	cfg.save_to_disk()


# ---- Device tier pick (first mobile launch) ----
# Cheap heuristic for classifying device tier on first mobile launch.
# Records screen class only — does not override render resolution or adaptive quality.
func _pick_device_tier_if_unset() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	if String(cfg.device_tier) != "":
		return
	var sz: Vector2i = DisplayServer.screen_get_size()
	var short_side: int = min(sz.x, sz.y) if sz.x > 0 and sz.y > 0 else 0
	var ram_gb: float = 0.0
	if OS.has_method("get_memory_info"):
		var info: Dictionary = OS.get_memory_info()
		var total: int = int(info.get("physical", 0))
		if total > 0:
			ram_gb = float(total) / (1024.0 * 1024.0 * 1024.0)
	var low_ram: bool = ram_gb > 0.0 and ram_gb < 3.5
	if low_ram or short_side < 900:
		cfg.device_tier = "low"
	elif short_side >= 1500:
		cfg.device_tier = "high"
	else:
		cfg.device_tier = "mid"
	_seed_render_budget_for_tier(cfg, String(cfg.device_tier))
	cfg.save_to_disk()
	print_verbose("[walstad_loom] device_tier picked: %s (short side %d px, %.1f GB RAM)" \
		% [cfg.device_tier, short_side, ram_gb])


# First-launch render budget. Without this every device — a 3 GB phone
# included — booted at the desktop default of 1024x576 and only found its way
# down through the adaptive scaler, which costs the player several seconds of
# stutter and a SubViewport reallocation per step. Desktop keeps its default;
# only handhelds get seeded.
const _TIER_RENDER_SEED := {
	"low": Vector2i(384, 216),
	"mid": Vector2i(512, 288),
	"high": Vector2i(768, 432),
}


func _seed_render_budget_for_tier(cfg: Node, tier: String) -> void:
	if cfg == null or not _is_mobile():
		return
	if not _TIER_RENDER_SEED.has(tier):
		return
	var seed_res: Vector2i = _TIER_RENDER_SEED[tier]
	cfg.set("render_width", seed_res.x)
	cfg.set("render_height", seed_res.y)
	# Low-tier handhelds also start with the cheap post stack; the adaptive
	# controller can still walk it back up if the device turns out to cope.
	if tier == "low":
		_adaptive_shader_cost = 2
	elif tier == "mid":
		_adaptive_shader_cost = 1
	# The first _apply_render_config() already ran from _on_viewport_resized()
	# with the desktop default, so re-apply now that the budget is seeded.
	_apply_render_config()
	if _adaptive_shader_cost > 0:
		_apply_adaptive_shader_cost()
	print_verbose("[walstad_loom] seeded render budget %dx%d for tier %s"
		% [seed_res.x, seed_res.y, tier])


# ---- FPS cap (battery saver) ----
func _apply_fps_cap() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	# First-mobile-launch default: if no cap is set, lock to 30 — sim ticks
	# at 10Hz independent of frame rate so 30fps is plenty smooth for the
	# tank's gentle motion, and it ~halves GPU power vs 60. User can lift
	# the cap in settings (Advanced → Performance).
	if _is_mobile() and int(cfg.fps_cap) == 0:
		cfg.fps_cap = 30
		cfg.save_to_disk()
	# Battery saver forces 30 regardless of what fps_cap is set to.
	if bool(cfg.get("battery_saver")) and int(cfg.fps_cap) != 30:
		cfg.fps_cap = 30
		cfg.save_to_disk()
	if int(cfg.fps_cap) > 0:
		Engine.max_fps = int(cfg.fps_cap)
	# Apply the shader-cost knobs for battery saver. The palette-quantize
	# shader on the Display TextureRect runs at OUTPUT resolution (~2.6M px
	# on a Pixel 10), so each per-pixel branch we kill is real GPU work
	# saved. Battery saver = no bloom post-process, no region-aware dither
	# branch, no palette bank-lock second-search loop, and a dimmer dither.
	# Visually quieter and noticeably cooler.
	_apply_battery_saver_visuals()


# Toggle the heavy parts of the palette / post-process pipeline based on
# TankConfig.battery_saver. Called from _apply_fps_cap on startup and from
# the settings toggle whenever the user flips it. Reads the current display
# ShaderMaterial and writes uniforms; falls back to a no-op if the material
# isn't ready yet (e.g. called before _apply_render_config in _ready).
func _apply_battery_saver_visuals() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var sm := _quantize_material()
	if sm == null:
		return
	var saver: bool = bool(cfg.get("battery_saver"))
	if saver:
		sm.set_shader_parameter("bloom_strength", 0.0)
		sm.set_shader_parameter("outline_strength", 0.0)
		sm.set_shader_parameter("crt_strength", 0.0)
	# PigmentField extends Node — no .visible. Tier 2 parks the ping-pong
	# buffers; restore respects the adaptive ladder if it already dropped us.
	if _pigment_field != null and is_instance_valid(_pigment_field):
		if saver or _adaptive_shader_cost >= 2:
			_pigment_field.call("apply_tier", 2)
		else:
			_pigment_field.call("apply_tier", int(cfg.get("shader_perf_tier")))
	if world != null and world.has_method("apply_particle_budget"):
		world.apply_particle_budget((0.5 if saver else 1.0) * float(cfg.get("particle_scale")))
	var look_id := _RenderLook.resolve_id(String(cfg.get("render_look")))
	if saver and look_id != "pixel":
		_bind_look_pass(look_id, 2)
		if is_instance_valid(_flow_view):
			_flow_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if saver:
		sm.set_shader_parameter("bloom_strength", 0.0)
		sm.set_shader_parameter("region_aware_dither", 0.0)
		sm.set_shader_parameter("palette_bank_lock", 0.0)
		sm.set_shader_parameter("outline_strength", 0.0)
		sm.set_shader_parameter("crt_strength", 0.0)
		sm.set_shader_parameter("dither_strength", 0.4)
	else:
		# Restore the user's last-saved values (the Light panel writes these
		# to TankConfig). Reading from cfg keeps the user's preferences
		# intact across saver toggles.
		sm.set_shader_parameter("bloom_strength", float(cfg.get("pp_bloom_strength")))
		sm.set_shader_parameter("region_aware_dither",
			1.0 if cfg.get("dither_region_aware") else 0.0)
		sm.set_shader_parameter("palette_bank_lock",
			1.0 if cfg.get("palette_bank_lock") else 0.0)
		sm.set_shader_parameter("outline_strength", float(cfg.get("outline_strength")))
		sm.set_shader_parameter("creature_outline_strength", float(cfg.get("creature_outline_strength")))
		sm.set_shader_parameter("crt_strength", float(cfg.get("crt_strength")))
		sm.set_shader_parameter("dither_strength", float(cfg.get("dither_strength")))
		if is_instance_valid(_flow_view):
			_flow_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		# Saver's non-pixel path binds the lite look and returns early — put the
		# full pass back unless the adaptive ladder has already stepped to lite.
		var look_tier := 2 if _adaptive_shader_cost >= 3 else 0
		_bind_look_pass(look_id, look_tier)


# ---- Welcome-back toast ----
# Cheap floating Label that auto-fades after a few seconds. Doesn't
# fast-forward the sim — that'd risk creature/state divergence. Players
# accept a soft "you were away" message readily; sim time-skip would need
# a more careful implementation.
func _comms_quiet_active() -> bool:
	var cfg := _cfg()
	return cfg != null and bool(cfg.sentience_voice_off)


# Mark everything currently ON SCREEN as read.
#
# This used to re-implement the panel's filtering against main's own copy of
# the filter state. Once the panel owned that state, main's copy went stale —
# so this would have marked the wrong set read. Ask the panel what it is
# actually showing instead of guessing.
func _mark_visible_notifications_read() -> void:
	if _notifications_panel == null or not is_instance_valid(_notifications_panel):
		return
	for n in _notifications_panel.visible_rows(_notifications):
		n["read"] = true
	_update_notification_badge()


func claim_return_ceremony(kind: String) -> bool:
	return CommsInbox.claim_return_ceremony(_comms_state, kind)


func _flush_return_welcome_if_needed() -> void:
	# Away recap already claimed the ceremony during load — skip welcome.
	if CommsInbox.return_ceremony(_comms_state) == "away":
		return
	_show_welcome_back_if_returning()


func _note_resident_death(name_str: String) -> void:
	var now_s: float = Time.get_ticks_msec() / 1000.0
	CommsInbox.note_death(_comms_state, name_str, now_s)
	if _comms_death_flush_armed:
		return
	_comms_death_flush_armed = true
	get_tree().create_timer(CommsInbox.DEATH_WINDOW_S).timeout.connect(_flush_death_summary)


func _flush_death_summary() -> void:
	_comms_death_flush_armed = false
	var summary: Dictionary = CommsInbox.flush_death_summary(_comms_state)
	if summary.is_empty():
		return
	_push_notification(
		String(summary.get("kind", "residents")),
		String(summary.get("severity", NOTIF_SEVERITY_IMPORTANT)),
		String(summary.get("title", "In memoriam")),
		String(summary.get("body", "")),
		true
	)


func _maybe_show_voice_tier_chip() -> void:
	# COMMS #161 — once per session, honest voice tier.
	if _comms_tier_chip_shown:
		return
	_comms_tier_chip_shown = true
	var quiet: bool = _comms_quiet_active()
	if quiet:
		return
	var director := AppServices.ai_director()
	var tier: String = "template"
	if director != null:
		if director.has_method("_update_active_llm_tier"):
			director._update_active_llm_tier()
		tier = String(director.get("active_llm_tier"))
	var line: String = CommsInbox.tier_chip_line(tier)
	_push_notification("system", NOTIF_SEVERITY_INFO, "Voice", line, true)


## COMMS #401 — ambient captions rate-limited via shared policy.
func request_ambient_caption(text: String) -> bool:
	if text.strip_edges() == "":
		return false
	var quiet: bool = _comms_quiet_active()
	var now_s: float = Time.get_ticks_msec() / 1000.0
	return CommsInbox.caption_allowed(_comms_state, now_s, quiet)


func _show_welcome_back_if_returning() -> void:
	var cfg := _cfg()
	if cfg == null:
		return
	var last_quit: int = int(cfg.last_quit_unix)
	if last_quit <= 0:
		return
	var now: int = int(Time.get_unix_time_from_system())
	var delta: int = now - last_quit
	if delta < 30:
		return  # ignore brief reloads
	# COMMS #241 — XOR with away recap.
	if not claim_return_ceremony("welcome"):
		return
	var msg: String = "Welcome back. You were away for %s." % _format_duration(delta)
	_push_notification("welcome_back", NOTIF_SEVERITY_IMPORTANT, "Welcome back", msg, true)


func _on_species_discovered(entry: Dictionary) -> void:
	_show_discovery_toast(entry)


func _show_discovery_toast(entry: Dictionary) -> void:
	if entry.is_empty():
		return
	# Legacy discovery-toast state (pre-notification-center). We keep these
	# fields nulled so old hot-reload references stay valid without rendering
	# duplicate UI.
	if _discovery_toast_tween != null and _discovery_toast_tween.is_valid():
		_discovery_toast_tween.kill()
	_discovery_toast_tween = null
	_discovery_toast = null
	var otype: String = String(entry.get("organism_type", "fish"))
	var icon: String = UiIcons.fauna_label(otype)
	var display_name: String = String(entry.get("display_name", "?"))
	var gen: int = int(entry.get("generation", 0))
	var src: String = String(entry.get("source", ""))
	var src_hint: String = ""
	if src == "founder":
		src_hint = " · founder"
	elif src == "store" or src == "adopt":
		src_hint = " · adopted"
	_push_notification(
		"discovery",
		NOTIF_SEVERITY_INFO,
		"New discovery",
		"%s %s (gen %d)%s" % [icon, display_name, gen, src_hint],
		false
	)


func _spawn_welcome_label(text: String) -> void:
	if _welcome_toast_tween != null and _welcome_toast_tween.is_valid():
		_welcome_toast_tween.kill()
		_welcome_toast_tween = null
	if _welcome_label != null and is_instance_valid(_welcome_label):
		_welcome_label.queue_free()
		_welcome_label = null
	var lab := Label.new()
	lab.text = text
	lab.add_theme_color_override("font_color", Color(1, 1, 0.85, 1))
	PanelTheme.apply_hud_text_shadow(lab)
	lab.add_theme_font_size_override("font_size", 14 if _is_mobile() else 13)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.anchor_left = 0.0
	lab.anchor_right = 0.0
	lab.anchor_top = 1.0
	lab.anchor_bottom = 1.0
	lab.offset_left = PanelTheme.EDGE_MARGIN
	lab.offset_right = PanelTheme.EDGE_MARGIN + PanelTheme.TOAST_STACK_W
	lab.offset_top = -(_hud_bottom_inset() + PanelTheme.TOAST_STACK_H + 8.0)
	lab.offset_bottom = -(_hud_bottom_inset() + PanelTheme.TOAST_STACK_H - 24.0)
	add_child(lab)
	_welcome_label = lab
	# Fade out after 4 seconds. Use a tween so the message gently disappears
	# instead of yanking on/off.
	_welcome_toast_tween = create_tween()
	_welcome_toast_tween.tween_interval(4.0)
	_welcome_toast_tween.tween_property(lab, "modulate:a", 0.0, 1.5)
	_welcome_toast_tween.tween_callback(_clear_welcome_label)


func _clear_welcome_label() -> void:
	_welcome_toast_tween = null
	if _welcome_label != null and is_instance_valid(_welcome_label):
		_welcome_label.queue_free()
	_welcome_label = null


func _format_duration(seconds: int) -> String:
	if seconds < 60:
		return "%d seconds" % seconds
	if seconds < 3600:
		return "%d min" % int(seconds / 60.0)
	if seconds < 86400:
		var h: int = int(seconds / 3600.0)
		var m: int = int((seconds % 3600) / 60.0)
		if m == 0:
			return "%d hr" % h
		return "%d hr %d min" % [h, m]
	return "%d days" % int(seconds / 86400.0)


# ---- Haptic feedback ----
# Short vibration on key actions (photo, undo, place, speed change). 15-30ms
# is the "tactile click" range; longer than 50ms starts to feel annoying.
# Input.vibrate_handheld is a no-op on desktop.
func _haptic(duration_ms: int = 15, pattern: String = "tick") -> void:
	# Hover never buzzes. A feed is two soft taps. A glass tap is one light tick.
	if pattern == "hover":
		return
	if _is_mobile():
		Input.vibrate_handheld(duration_ms)
	_rumble(duration_ms, pattern)


func _rumble(duration_ms: int, pattern: String) -> void:
	var pads: Array = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var weak: float = 0.18 if pattern == "feed" else 0.1
	var strong: float = 0.04
	var seconds: float = float(duration_ms) / 1000.0
	for id in pads:
		Input.start_joy_vibration(int(id), weak, strong, seconds)
	if pattern == "feed":
		var again := get_tree()
		if again == null:
			return
		again.create_timer(0.06).timeout.connect(func() -> void:
			for id in Input.get_connected_joypads():
				Input.start_joy_vibration(int(id), 0.1, 0.0, 0.04))


func _toggle_cheat_sheet() -> void:
	if _onboarding != null:
		_onboarding.toggle_help()
		return
	if _cheat_sheet != null and is_instance_valid(_cheat_sheet):
		_cheat_sheet.queue_free()
		_cheat_sheet = null
		return
	_cheat_sheet = Control.new()
	_cheat_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cheat_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_cheat_sheet.z_index = 280
	add_child(_cheat_sheet)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_toggle_cheat_sheet())
	_cheat_sheet.add_child(bg)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -240
	panel.offset_top = -220
	panel.offset_right = 240
	panel.offset_bottom = 220
	PanelTheme.apply_modal_chrome(panel)
	_cheat_sheet.add_child(panel)
	# House shell: header × over a scrolling list (was a full-width primary
	# Close at the bottom).
	var shell: Dictionary = PanelTheme.make_panel_shell("Controls", _toggle_cheat_sheet)
	panel.add_child(shell.root)
	var vb: VBoxContainer = shell.body
	vb.add_theme_constant_override("separation", 6)
	var lines: PackedStringArray = OnboardingLegibility.cheat_sheet_lines(
			_is_mobile(), _gamepad() != null and _gamepad().is_gamepad_active())
	for line in lines:
		var lab := Label.new()
		lab.text = line
		lab.add_theme_font_size_override("font_size", 13)
		lab.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
		vb.add_child(lab)
	PanelTheme.schedule_couch_focus(_cheat_sheet, PackedStringArray(["×"]))


func _maybe_show_coachmarks() -> void:
	# Gate permanent skips before enqueue — a null factory means "retry later",
	# not "already seen" (intro_dialog_queue re-queues nulls without burning keys).
	if bool(OnboardingLegibility.global_pref("tour_complete", false)):
		return
	if bool(_global_pref("coachmarks_seen", false)):
		return
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		return
	if walkthrough_overlay != null and walkthrough_overlay.visible:
		return
	queue_intro_dialog("coachmarks", func() -> Control:
		_show_coachmarks_now()
		return _coachmark_overlay)


func _show_coachmarks_now() -> void:
	if bool(OnboardingLegibility.global_pref("tour_complete", false)):
		return
	if bool(_global_pref("coachmarks_seen", false)):
		return
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		return
	if walkthrough_overlay != null and walkthrough_overlay.visible:
		return
	_show_coachmark_step(0)


func _place_coachmark(panel: Control, step: int) -> void:
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	if step == 0:
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.offset_left = -420.0
		panel.offset_right = -76.0
		panel.offset_top = 72.0
		panel.offset_bottom = 210.0
	elif step == 1:
		panel.offset_left = -260.0
		panel.offset_right = 260.0
		panel.offset_top = 56.0
		panel.offset_bottom = 190.0
	else:
		panel.anchor_top = 1.0
		panel.anchor_bottom = 1.0
		panel.offset_left = -260.0
		panel.offset_right = 260.0
		panel.offset_top = -150.0
		panel.offset_bottom = -24.0


func _show_coachmark_step(step: int) -> void:
	if _coachmark_overlay != null and is_instance_valid(_coachmark_overlay):
		_coachmark_overlay.queue_free()
		_coachmark_overlay = null
	var hints: Array[String] = [
		"Use the right rail: Create · World · Look · System · Alerts",
		"Tap the stat chips at the top for water chemistry and history",
		"Click water to feed · pick food in the footer · drag to orbit.",
	]
	if step >= hints.size():
		_set_global_pref("coachmarks_seen", true)
		return
	_coachmark_step = step
	_coachmark_overlay = Control.new()
	_coachmark_overlay.name = "CoachmarkOverlay"
	_coachmark_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_coachmark_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	# Wish #279 — use the theme band so chips/toasts stay below coachmarks
	# and walkthrough/tutorials can still layer above when needed.
	_coachmark_overlay.z_index = PanelTheme.Z_COACHMARK
	add_child(_coachmark_overlay)
	move_child(_coachmark_overlay, get_child_count() - 1)
	var panel := PanelContainer.new()
	_place_coachmark(panel, step)
	panel.add_theme_stylebox_override("panel", PanelTheme.tooltip_panel_stylebox())
	_coachmark_overlay.add_child(panel)
	if AccessibilityRuntime.reduced_motion_enabled():
		panel.modulate.a = 1.0
	else:
		panel.modulate.a = 0.0
		var fade := panel.create_tween()
		fade.tween_property(panel, "modulate:a", 1.0, 0.22)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	var title := Label.new()
	title.text = tr("Tip %d of %d") % [step + 1, hints.size()]
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", PanelTheme.SECTION_FG)
	vb.add_child(title)
	var body := Label.new()
	body.text = hints[step]
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 14)
	body.add_theme_color_override("font_color", PanelTheme.LABEL_FG)
	vb.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var skip := PanelTheme.make_secondary_button("Skip")
	skip.pressed.connect(func():
		_set_global_pref("coachmarks_seen", true)
		if is_instance_valid(_coachmark_overlay):
			_coachmark_overlay.queue_free()
		_coachmark_overlay = null)
	row.add_child(skip)
	var next := PanelTheme.make_primary_button("Next" if step + 1 < hints.size() else "Done")
	next.pressed.connect(func():
		if is_instance_valid(_coachmark_overlay):
			_coachmark_overlay.queue_free()
		_coachmark_overlay = null
		_show_coachmark_step(step + 1))
	row.add_child(next)


# ---- Tutorial overlay ----
# Built on first launch (desktop + mobile). A semi-transparent
# panel with gesture hints and a single OK button that persists
# tutorial_seen=true so it never returns. Doesn't block sim — user can
# dismiss instantly or admire the tank behind it.
func _dismiss_blocking_overlays() -> bool:
	# One layer per press — innermost / most transient UI first.
	var info_popup: Node = get_node_or_null("InfoPopup")
	if info_popup != null and is_instance_valid(info_popup):
		info_popup.queue_free()
		return true
	var quit_confirm: Node = get_node_or_null("QuitConfirm")
	if quit_confirm != null and is_instance_valid(quit_confirm):
		quit_confirm.queue_free()
		return true
	var ollama_modal: Node = get_node_or_null("OllamaOnboardingModal")
	if ollama_modal != null and is_instance_valid(ollama_modal):
		ollama_modal.queue_free()
		return true
	if _photo_album != null and is_instance_valid(_photo_album):
		_close_photo_album()
		return true
	if _close_gamepad_menu():
		return true
	if _onboarding != null and _onboarding.has_method("dismiss_card") \
			and bool(_onboarding.call("dismiss_card")):
		return true
	if _onboarding != null and _onboarding.has_method("dismiss_nudge") \
			and bool(_onboarding.call("dismiss_nudge")):
		return true
	if _close_rail_flyout():
		return true
	if _chip_popup_key != "":
		_close_chip_popups()
		return true
	if _cheat_sheet != null and is_instance_valid(_cheat_sheet):
		_toggle_cheat_sheet()
		return true
	# Registered panels (columns + modals) close newest-first — the manager's
	# Escape order. The explicit checks below remain as a fallback for a
	# panel that is open but not (yet) registered.
	if _ui_panels != null and _ui_panels.close_top():
		_sync_rail_toggles()
		return true
	if _vessel_picker != null and PanelTheme.is_panel_open(_vessel_picker):
		close_vessel_picker()
		return true
	if _mind_panel != null and PanelTheme.is_panel_open(_mind_panel):
		close_mind_panel()
		return true
	if _chronicle_panel != null and PanelTheme.is_panel_open(_chronicle_panel):
		close_chronicle_panel()
		return true
	if _milestones_panel != null and PanelTheme.is_panel_open(_milestones_panel):
		close_milestones_panel()
		return true
	if _camera_views_panel != null and PanelTheme.is_panel_open(_camera_views_panel):
		_close_camera_views_panel()
		return true
	if _residents_panel != null and _residents_panel.visible:
		_close_residents_panel()
		return true
	if _notifications_panel != null and _notifications_panel.visible:
		_close_notifications_panel()
		_sync_rail_toggles()
		return true
	if is_instance_valid(_light_panel) and _light_panel.visible:
		_close_light_panel()
		return true
	# is_panel_open() rather than .visible: a panel mid-close is still visible,
	# and a second Escape must fall through to the next layer instead of
	# re-opening the one that is already on its way out.
	if PanelTheme.is_panel_open(settings_panel):
		if settings_panel.has_method("toggle"):
			settings_panel.toggle()
		else:
			PanelTheme.transition_panel(settings_panel, false, "right")
		if _ui_panels != null:
			_ui_panels.notify_side_closed(UiPanelManager.SIDE_SETTINGS)
		_sync_rail_toggles()
		return true
	if PanelTheme.is_panel_open(render_panel):
		PanelTheme.transition_panel(render_panel, false, "right")
		if _ui_panels != null:
			_ui_panels.notify_side_closed(UiPanelManager.SIDE_RENDER)
		_sync_rail_toggles()
		return true
	if PanelTheme.is_panel_open(sound_panel):
		if sound_panel.has_method("_close"):
			sound_panel._close()
		else:
			PanelTheme.transition_panel(sound_panel, false, "right")
		if _ui_panels != null:
			_ui_panels.notify_side_closed(UiPanelManager.SIDE_SOUND)
		_sync_rail_toggles()
		return true
	if creature_creator_panel != null and creature_creator_panel.visible:
		if creature_creator_panel.has_method("close"):
			creature_creator_panel.close()
		else:
			creature_creator_panel.visible = false
		if _ui_panels != null:
			_ui_panels.notify_modal_closed(UiPanelManager.MODAL_CREATOR)
		_sync_rail_toggles()
		return true
	if adopt_panel != null and adopt_panel.visible:
		adopt_panel.visible = false
		adopt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _ui_panels != null:
			_ui_panels.notify_modal_closed(UiPanelManager.MODAL_ADOPT)
		_sync_rail_toggles()
		return true
	if library_panel != null and library_panel.visible:
		if library_panel.has_method("close"):
			library_panel.close()
		else:
			library_panel.visible = false
		if _ui_panels != null:
			_ui_panels.notify_modal_closed(UiPanelManager.MODAL_LIBRARY)
		_sync_rail_toggles()
		return true
	if walkthrough_overlay != null and walkthrough_overlay.visible:
		if walkthrough_overlay.has_method("_finish"):
			walkthrough_overlay._finish()
		else:
			walkthrough_overlay.visible = false
		return true
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		_dismiss_tutorial_overlay(_tutorial_overlay)
		return true
	if _ui_panels != null and _ui_panels.is_modal_open():
		_ui_panels.close_modal()
		_sync_rail_toggles()
		return true
	if _radial_menu != null and is_instance_valid(_radial_menu):
		_dismiss_radial_menu()
		return true
	if _aquascape.is_active:
		_gamepad_toggle_aquascape()
		return true
	return false


func queue_intro_dialog(key: String, factory: Callable) -> void:
	if _intro_dialog_queue == null:
		_intro_dialog_queue = preload("res://scripts/intro_dialog_queue.gd").new()
		_intro_dialog_queue.blocked = _intro_dialog_blocked
		add_child(_intro_dialog_queue)
	_intro_dialog_queue.enqueue(key, func() -> Control:
		_touches.clear()
		_touch_prev.clear()
		_touch_active = false
		_long_press_fired = true
		_orbiting = false
		_suppress_drag_until_release = true
		if _onboarding != null:
			_onboarding.dismiss_nudge()
		return factory.call() as Control)


func _intro_dialog_active() -> bool:
	return (_intro_dialog_queue != null and _intro_dialog_queue.has_active()) or is_instance_valid(_coachmark_overlay)


func _intro_dialog_blocked() -> bool:
	if walkthrough_overlay != null and walkthrough_overlay.visible:
		return true
	if is_instance_valid(_coachmark_overlay):
		return true
	if _ui_panels != null and _ui_panels.is_any_panel_open():
		return true
	if _onboarding != null and _onboarding.has_method("has_help_open"):
		return _onboarding.has_help_open()
	return false


func _maybe_show_tutorial() -> void:
	# Permanent skips gate here so the intro queue never sees a null factory
	# for an already-seen tutorial (null = transient retry, key stays reserved).
	if bool(_global_pref("tutorial_seen", false)):
		return
	var cfg := _cfg()
	if cfg != null and cfg.tutorial_seen:
		_set_global_pref("tutorial_seen", true)
		return
	queue_intro_dialog("tutorial", func() -> Control:
		_show_tutorial_now()
		return _tutorial_overlay)


func _show_tutorial_now() -> void:
	if bool(_global_pref("tutorial_seen", false)):
		return
	var cfg := _cfg()
	if cfg != null and cfg.tutorial_seen:
		_set_global_pref("tutorial_seen", true)
		return
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		return
	var overlay := Control.new()
	overlay.name = "TutorialOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.set_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 500
	add_child(overlay)
	move_child(overlay, get_child_count() - 1)
	# Dim background — dismiss on tap outside the card only.
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.set_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			_dismiss_tutorial_overlay(overlay)
		elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_dismiss_tutorial_overlay(overlay))
	overlay.add_child(bg)
	# Centered scrollable panel so the Got-it button stays reachable on
	# small screens / Windows scaling where a fixed-height card clips.
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -220
	panel.offset_top = -200
	panel.offset_right = 220
	panel.offset_bottom = 200
	PanelTheme.apply_modal_chrome(panel)
	overlay.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(400, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vb)
	var title := Label.new()
	title.text = tr("Welcome to your tank")
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1, 0.9, 0.6, 1))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	# Touch-grammar vs keyboard/mouse-grammar hints. On mobile the user never
	# touches a keyboard, so any mention of "press 9/0" or "press ?" reads as
	# unfinished. Build the bullet list for the actual input modality.
	var hints: Array[String] = []
	if _is_mobile():
		hints = [
			"• Drag to orbit the tank",
			"• Pinch to zoom · two-finger drag to pan",
			"• Two-finger twist to rotate the view",
			"• Tap a creature to follow it",
			"• Tap empty water to drop food",
			"• Double-tap anywhere to reset the camera",
			"• Long-press in build mode for the tool menu",
			"• Swipe from the right edge to open settings",
			"• Stat chips at top — tap for water & history",
		]
	else:
		hints = [
			"• Drag to orbit · Shift/Space-drag or middle-drag to pan",
			"• Scroll or two-finger trackpad to zoom · pinch also zooms",
			"• WASD pans · arrow keys orbit · Alt+←/→ cycles follow · F resets",
			"• Pick food in the footer, then click water to feed",
			"• Click a creature to follow it · G for auto-orbit",
			"• Stat chips at top — click for water & history",
			"• Right rail — Create · World · Look · System · Alerts",
			"• Press ? for the full controls list",
		]
	for h in hints:
		var lab := Label.new()
		lab.text = h
		lab.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 1))
		lab.add_theme_font_size_override("font_size", 14)
		vb.add_child(lab)
	var ok := PanelTheme.make_primary_button("Got it")
	ok.custom_minimum_size = Vector2(0, 48)
	ok.focus_mode = Control.FOCUS_ALL
	ok.pressed.connect(func():
		_dismiss_tutorial_overlay(overlay))
	vb.add_child(ok)
	_tutorial_overlay = overlay
	ok.call_deferred("grab_focus")


func _dismiss_tutorial_overlay(overlay: Control) -> void:
	_set_global_pref("tutorial_seen", true)
	_haptic(12)
	if is_instance_valid(overlay):
		overlay.queue_free()
	_tutorial_overlay = null
	call_deferred("_maybe_show_coachmarks")


# ---- Aquascape long-press radial menu (mobile only) ----
# Shown when the user long-presses inside aquascape mode. 4 buttons arranged
# around the finger position; tapping one selects the tool, tapping outside
# (or on the same press release) dismisses. Replaces the auto-orbit
# long-press gesture WHEN aquascape mode is active.
func _show_radial_menu(center: Vector2) -> void:
	_dismiss_radial_menu()
	var overlay := Control.new()
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	# Tap on background dismisses without selecting.
	overlay.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			_dismiss_radial_menu()
		elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_dismiss_radial_menu())
	add_child(overlay)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.35)
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(bg)
	# 4 tool buttons around the touch point. Lay out at 0/90/180/270 degrees.
	var defs := [
		{"key": "block", "label": "block",   "angle": -PI / 2, "color": Color8(180, 200, 255)},
		{"key": "eraser",  "label": "erase",   "angle": 0.0,     "color": Color8(220, 90, 90)},
		{"key": "line",    "label": "line",    "angle": PI / 2,  "color": Color8(140, 255, 180)},
		{"key": "object",  "label": "object",  "angle": PI,      "color": Color8(255, 220, 140)},
	]
	var ring_radius: float = 90.0
	var btn_size: Vector2 = Vector2(72, 56)
	for def in defs:
		var btn := Button.new()
		btn.text = String(def["label"])
		btn.custom_minimum_size = btn_size
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_color_override("font_color", def["color"])
		var key: String = String(def["key"])
		btn.pressed.connect(func():
			_aquascape.set_tool(key)
			_haptic(18)
			_dismiss_radial_menu())
		var angle: float = float(def["angle"])
		var bx: float = center.x + cos(angle) * ring_radius - btn_size.x * 0.5
		var by: float = center.y + sin(angle) * ring_radius - btn_size.y * 0.5
		btn.anchor_left = 0.0
		btn.anchor_top = 0.0
		btn.anchor_right = 0.0
		btn.anchor_bottom = 0.0
		btn.offset_left = bx
		btn.offset_top = by
		btn.offset_right = bx + btn_size.x
		btn.offset_bottom = by + btn_size.y
		overlay.add_child(btn)
	_radial_menu = overlay


func _dismiss_radial_menu() -> void:
	if _radial_menu != null and is_instance_valid(_radial_menu):
		_radial_menu.queue_free()
	_radial_menu = null


# ---- Status / photo toasts (PLAYER_WISH #81, #121) ----
# Corner confirmation for photo, autosave, and care — desktop and mobile.
func _show_photo_toast(path: String) -> void:
	var file_name: String = path.get_file()
	_push_notification("system", NOTIF_SEVERITY_INFO, "Photo saved", file_name, false)
	_show_status_toast("Photo saved · %s" % file_name, path)


func _show_status_toast(message: String, reveal_path: String = "") -> void:
	if message.strip_edges() == "":
		return
	# COMMS #1/#121 — status joins quiet matrix (autosave hush when quiet).
	if not CommsInbox.allows_status_toast(message, _comms_quiet_active()):
		return
	if _status_toast != null and is_instance_valid(_status_toast):
		_status_toast.queue_free()
	_status_toast = null
	if _status_toast_tween != null and is_instance_valid(_status_toast_tween):
		_status_toast_tween.kill()
	_status_toast_tween = null
	var toast_panel := PanelContainer.new()
	toast_panel.name = "StatusToast"
	toast_panel.mouse_filter = Control.MOUSE_FILTER_STOP if reveal_path != "" else Control.MOUSE_FILTER_IGNORE
	toast_panel.z_index = PanelTheme.Z_CENTRE_TOAST
	toast_panel.add_theme_stylebox_override("panel", PanelTheme.make_toast_style())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	toast_panel.add_child(row)
	var lab := Label.new()
	lab.text = message
	PanelTheme.apply_font(lab, PanelTheme.FONT_SANS, PanelTheme.SIZE_SMALL)
	lab.add_theme_color_override("font_color", Color(0.88, 0.96, 0.90, 1.0))
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lab)
	if reveal_path != "":
		var reveal := Button.new()
		reveal.text = tr("Reveal")
		reveal.focus_mode = Control.FOCUS_NONE
		reveal.tooltip_text = tr("Show in folder")
		PanelTheme.apply_font(reveal, PanelTheme.FONT_SANS, PanelTheme.SIZE_SMALL)
		PanelTheme.style_hud_toggle_button(reveal, false)
		var abs_path: String = reveal_path
		if abs_path.begins_with("user://") or abs_path.begins_with("res://"):
			abs_path = ProjectSettings.globalize_path(abs_path)
		reveal.pressed.connect(func() -> void:
			if abs_path != "" and FileAccess.file_exists(abs_path):
				OS.shell_show_in_file_manager(abs_path)
			elif abs_path != "":
				OS.shell_show_in_file_manager(abs_path.get_base_dir()))
		row.add_child(reveal)
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_panel.anchor_left = 0.5
	toast_panel.anchor_right = 0.5
	toast_panel.anchor_top = 1.0
	toast_panel.anchor_bottom = 1.0
	toast_panel.offset_left = -180
	toast_panel.offset_right = 180
	toast_panel.offset_top = -118
	toast_panel.offset_bottom = -78
	toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(toast_panel)
	_status_toast = toast_panel
	_relayout_bottom_centre(_ui_regions()[HudLayout.BOTTOM_CENTRE])
	var hold: float = 2.4 if reveal_path != "" else 1.25
	_status_toast_tween = create_tween()
	_status_toast_tween.tween_interval(hold)
	_status_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.55)
	_status_toast_tween.tween_callback(func() -> void:
		if is_instance_valid(toast_panel):
			toast_panel.queue_free()
		if _status_toast == toast_panel:
			_status_toast = null)


# ---------------------------------------------------------------------------
# Direct light manipulation
#
# No modes. The handles fade in as the cursor approaches the lamp, you drag
# them, and that is the whole interaction:
#
#   drag the LAMP ring  - move the lamp across its mount plane
#   drag the AIM ring   - move where the cone lands on the substrate
#   Esc / right-click   - cancel the drag and put it back
#   release             - commit and save
#
# The previous version was double-click to enter a mode, drag, Escape to
# leave - four steps to nudge a lamp, with nothing on screen to suggest any
# of it was possible, and no way to undo a bad drag. Both handles are
# visible and directly draggable because the rig stores a PAIR: a lamp that
# always points at the same spot however you clamp it is a gimbal, and an
# aim with no lamp position cannot say "clipped to the back-right corner".
# ---------------------------------------------------------------------------

var _light_gizmo: LightGizmo = null
var _light_hover_kind: int = LightHandle.NONE
var _light_drag_kind: int = LightHandle.NONE
var _light_drag_before: Dictionary = {}
var _light_cursor_set: bool = false
# Drag frame, fixed at grab (LightHandle drag model).
var _light_drag_surface: int = LightHandle.SURFACE_FLAT
var _light_drag_view: Vector3 = Vector3.FORWARD
var _light_drag_plane_y: float = 0.0
var _light_drag_anchor: Vector3 = Vector3.INF
var _light_drag_grab: Vector3 = Vector3.INF
var _light_drag_root0: Vector3 = Vector3.INF
var _light_drag_aim0: Vector3 = Vector3.INF


func _light_cfg() -> Node:
	return AppServices.tank_config()


func _ensure_light_gizmo() -> LightGizmo:
	if is_instance_valid(_light_gizmo) and is_instance_valid(_light_gizmo):
		return _light_gizmo
	_light_gizmo = LightGizmo.new()
	_light_gizmo.name = "LightGizmo"
	# Above Display, below the panels: it annotates the tank, it is not
	# chrome that should sit over an open settings panel.
	if display != null and display.get_parent() != null:
		display.get_parent().add_child(_light_gizmo)
		display.get_parent().move_child(
			_light_gizmo, display.get_index() + 1)
	else:
		add_child(_light_gizmo)
	return _light_gizmo


func _viewport_to_window(sv: Vector2) -> Vector2:
	if display == null or sub_viewport == null \
			or sub_viewport.size.x <= 0 or sub_viewport.size.y <= 0:
		return sv
	var rect: Rect2 = display.get_global_rect()
	return rect.position + Vector2(
		sv.x / float(sub_viewport.size.x) * rect.size.x,
		sv.y / float(sub_viewport.size.y) * rect.size.y)


func _light_world_to_window(p: Vector3) -> Vector2:
	if camera == null or p == Vector3.INF or camera.is_position_behind(p):
		return Vector2.INF
	return _viewport_to_window(camera.unproject_position(p))


func _light_lamp_window() -> Vector2:
	if world == null or not world.has_method("has_movable_light") \
			or not world.has_movable_light():
		return Vector2.INF
	return _light_world_to_window(world.light_fixture_head_world())


func _light_aim_window() -> Vector2:
	if world == null or not world.has_method("light_aim_world"):
		return Vector2.INF
	return _light_world_to_window(world.light_aim_world())


# Gizmo visibility + hover, refreshed from mouse motion.
func _refresh_light_gizmo(window_pos: Vector2) -> void:
	var lamp: Vector2 = _light_lamp_window()
	if lamp == Vector2.INF:
		if is_instance_valid(_light_gizmo) and is_instance_valid(_light_gizmo):
			_light_gizmo.refresh(Vector2.INF, Vector2.INF, 0.0,
				LightHandle.NONE, LightHandle.NONE)
		_set_light_hover(LightHandle.NONE)
		return
	var aim: Vector2 = _light_aim_window()
	var reveal: float = LightHandle.reveal(window_pos, lamp)
	var kind: int = LightHandle.NONE
	if _light_drag_kind != LightHandle.NONE:
		kind = _light_drag_kind
		reveal = 1.0
	elif reveal > 0.05:
		kind = LightHandle.pick(window_pos, lamp, aim,
			LightHandle.grab_radius(_is_touch_active()))
	_set_light_hover(kind)
	_ensure_light_gizmo().refresh(
		lamp, aim, reveal, kind, _light_drag_kind)


func _set_light_hover(kind: int) -> void:
	if kind == _light_hover_kind:
		return
	_light_hover_kind = kind
	# Only the lamp itself glows - the aim ring is a target on the gravel,
	# not a light, and lighting it up would be a lie about what it is.
	if world != null and world.has_method("set_light_highlight"):
		world.set_light_highlight(kind == LightHandle.LAMP
			or _light_drag_kind == LightHandle.LAMP)
	var want_cursor: bool = kind != LightHandle.NONE
	if want_cursor != _light_cursor_set:
		_light_cursor_set = want_cursor
		Input.set_default_cursor_shape(
			Input.CURSOR_POINTING_HAND if want_cursor else Input.CURSOR_ARROW)


# Returns true when the event was consumed.
func _handle_light_handle_input(event: InputEvent) -> bool:
	if world == null or camera == null:
		return false
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_refresh_light_gizmo(mm.position)
		if _light_drag_kind != LightHandle.NONE:
			_light_drag_to(mm.position)
			return true
		# Hovering must never swallow motion - the camera still needs it.
		return false
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if _light_drag_kind != LightHandle.NONE:
			# Right-click aborts mid-drag, the same as Escape.
			if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				_cancel_light_drag()
				return true
			if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_end_light_drag()
				return true
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var lamp: Vector2 = _light_lamp_window()
			if lamp == Vector2.INF or _click_hits_interactive_hud(mb.position):
				return false
			var kind: int = LightHandle.pick(
				mb.position, lamp, _light_aim_window(),
				LightHandle.grab_radius(_is_touch_active()))
			if kind == LightHandle.NONE:
				return false
			return _begin_light_drag(kind, mb.position)
	return false


# The exact inverse of _viewport_to_window, so the ring is drawn and the
# drag is read through ONE mapping. _window_mouse_to_viewport ignores its
# argument and reads the live cursor instead.
func _window_to_viewport_exact(wp: Vector2) -> Vector2:
	if display == null or sub_viewport == null \
			or sub_viewport.size.x <= 0 or sub_viewport.size.y <= 0:
		return wp
	var rect: Rect2 = display.get_global_rect()
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return wp
	return Vector2(
		(wp.x - rect.position.x) / rect.size.x * float(sub_viewport.size.x),
		(wp.y - rect.position.y) / rect.size.y * float(sub_viewport.size.y))


# Cursor ray -> the drag surface chosen at grab.
func _light_surface_hit(window_pos: Vector2) -> Vector3:
	var sv: Vector2 = _window_to_viewport_exact(window_pos)
	return LightHandle.surface_hit(_light_drag_surface,
		camera.project_ray_origin(sv), camera.project_ray_normal(sv).normalized(),
		_light_drag_plane_y, _light_drag_anchor, _light_drag_view)


func _begin_light_drag(kind: int, window_pos: Vector2) -> bool:
	var cfg: Node = _light_cfg()
	if cfg == null or world == null or camera == null:
		return false
	# Snapshot BEFORE anything moves, so cancel restores "no aim" as no aim.
	# Nothing is written on press: the drag carries a grab offset, so a
	# click without a move changes nothing. (Pressing used to force the aim
	# to the tank centre and snap the lamp to the cursor before the mouse
	# had moved at all.)
	var anchor: Vector3 = world.light_fixture_head_world() \
		if kind == LightHandle.LAMP else world.light_aim_world()
	if anchor == Vector3.INF or not anchor.is_finite():
		return false
	var sv: Vector2 = _window_to_viewport_exact(window_pos)
	var dir: Vector3 = camera.project_ray_normal(sv).normalized()
	_light_drag_surface = LightHandle.choose_surface(dir)
	_light_drag_view = LightHandle.view_flat(dir)
	_light_drag_plane_y = anchor.y
	_light_drag_anchor = anchor
	_light_drag_grab = _light_surface_hit(window_pos)
	if _light_drag_grab == Vector3.INF:
		return false
	_light_drag_root0 = world.light_fixture_root_world()
	_light_drag_aim0 = world.light_aim_world()
	_light_drag_kind = kind
	_light_drag_before = LightHandle.snapshot(
		float(cfg.spot_offset_x), float(cfg.spot_offset_z),
		float(cfg.spot_aim_x), float(cfg.spot_aim_z))
	# The camera orbit is POLLED in _process, so consuming the press event
	# does not stop it: the same drag orbited the camera, and because the
	# lamp is placed from a camera ray, lamp and camera chased each other
	# around the room. Hold the orbit (and the click-to-feed) off until the
	# button is released.
	_suppress_drag_until_release = true
	_refresh_light_gizmo(window_pos)
	return true


func _end_light_drag() -> void:
	if _light_drag_kind == LightHandle.NONE:
		return
	_light_drag_kind = LightHandle.NONE
	var cfg: Node = _light_cfg()
	if cfg != null and LightHandle.snapshot_changed(
			_light_drag_before, float(cfg.spot_offset_x),
			float(cfg.spot_offset_z), float(cfg.spot_aim_x),
			float(cfg.spot_aim_z)):
		_persist_light_placement()
	_light_drag_before = {}
	_refresh_light_gizmo(get_viewport().get_mouse_position())


func _cancel_light_drag() -> void:
	if _light_drag_kind == LightHandle.NONE:
		return
	_light_drag_kind = LightHandle.NONE
	if not _light_drag_before.is_empty() and world != null \
			and world.has_method("set_light_placement"):
		var b: Dictionary = _light_drag_before
		world.set_light_placement(float(b.get("offset_x", 0.0)),
			float(b.get("offset_z", 0.0)),
			float(b.get("aim_x", LightingRig.AIM_OFF)),
			float(b.get("aim_z", LightingRig.AIM_OFF)))
	_light_drag_before = {}
	_refresh_light_gizmo(get_viewport().get_mouse_position())


func _light_drag_to(window_pos: Vector2) -> void:
	if world == null or camera == null or _light_drag_kind == LightHandle.NONE:
		return
	var hit: Vector3 = _light_surface_hit(window_pos)
	if hit == Vector3.INF:
		return
	var b: Dictionary = _light_drag_before
	var had_aim: bool = LightingRig.has_aim(
		float(b.get("aim_x", LightingRig.AIM_OFF)),
		float(b.get("aim_z", LightingRig.AIM_OFF)))
	if _light_drag_kind == LightHandle.LAMP:
		var root: Vector3 = LightHandle.dragged(
			_light_drag_root0, _light_drag_grab, hit)
		if root == Vector3.INF:
			return
		var off: Vector2 = world.light_head_offsets_for(root)
		var ax: float = LightingRig.AIM_OFF
		var az: float = LightingRig.AIM_OFF
		if had_aim and _light_drag_aim0 != Vector3.INF:
			# Moving the lamp carries its aim with it, so the beam keeps the
			# direction it had instead of swinging to a new target.
			var moved: Vector3 = world.light_head_target(off.x, off.y) \
				- _light_drag_root0
			var aim: Vector2 = world.light_aim_for(_light_drag_aim0 + moved)
			ax = aim.x
			az = aim.y
		world.set_light_placement(off.x, off.y, ax, az)
	else:
		var land: Vector3 = LightHandle.dragged(
			_light_drag_anchor, _light_drag_grab, hit)
		if land == Vector3.INF:
			return
		var aim2: Vector2 = world.light_aim_for(land)
		world.set_light_aim(aim2.x, aim2.y)


func _persist_light_placement() -> void:
	var cfg: Node = _light_cfg()
	if cfg == null:
		return
	if cfg.has_method("request_save_to_disk"):
		cfg.request_save_to_disk()
	var lg: Node = AppServices.app_log()
	if lg != null and lg.has_method("info"):
		lg.info("light", LightHandle.describe(
			float(cfg.spot_offset_x), float(cfg.spot_offset_z),
			float(cfg.spot_aim_x), float(cfg.spot_aim_z)))


# ---- Narrow public host APIs for panels and controllers (Item 35) ----

func apply_render_config() -> void:
	_apply_render_config()


func push_notification(kind: String, severity: String, title: String, body: String,
		show_toast: bool = false, meta: Dictionary = {}) -> void:
	_push_notification(kind, severity, title, body, show_toast, meta)


func aquascape_camera_snap(mode: String) -> void:
	_aquascape_camera_snap(mode)


func ui_toggle_side(id: String) -> void:
	_ui_toggle_side(id)


func ui_open_side(id: String) -> void:
	_ui_open_side(id)


func on_modal_closed(id: String) -> void:
	_on_modal_closed(id)


func window_mouse_to_viewport(mouse: Vector2) -> Vector2:
	return _window_mouse_to_viewport(mouse)


func is_mobile() -> bool:
	return _is_mobile()


func set_auto_orbit(on: bool) -> void:
	_auto_orbit = on


func push_time_pause(reason: String) -> void:
	_push_time_pause(reason)


func pop_time_pause(reason: String) -> void:
	_pop_time_pause(reason)


func sync_aquascape_chrome(active: bool) -> void:
	_sync_aquascape_chrome(active)


func render_header() -> void:
	_render_header()


func set_aquascape_fauna_hidden(hidden: bool) -> void:
	_set_aquascape_fauna_hidden(hidden)


func take_photo() -> void:
	_take_photo()


func haptic(duration_ms: int = 15, pattern: String = "tick") -> void:
	_haptic(duration_ms, pattern)
