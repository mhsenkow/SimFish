# Achievements / milestones list (VISUAL_TRUTH_500 #432).
#
# Thin view over Milestones.rows() — the same contract SteamAchievements
# uses, so the trophy room cannot drift from the overlay. Progress and
# earned dates come from the live stats sample plus unlock timestamps
# persisted in user://steam_stats.json (with notification history as a
# fallback for older unlocks).

extends PanelContainer
class_name MilestonesPanel

const _MILESTONE_PREFIX: String = "Milestone — "
const _MONTHS: PackedStringArray = [
	"Jan", "Feb", "Mar", "Apr", "May", "Jun",
	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]

var main_ref: Node = null

var _body: VBoxContainer = null
var _summary: Label = null
var _empty: Label = null
var _groups: VBoxContainer = null

# api_name -> unix seconds; set before refresh or derived from notifications.
var unlock_dates: Dictionary = {}


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PanelTheme.PANEL_MIN_W, 360)
	z_index = UiLayers.SIDE_PANEL
	PanelTheme.apply_panel_chrome(self)
	_build_ui()


func _build_ui() -> void:
	var shell: Dictionary = PanelTheme.make_panel_shell(
			tr("Milestones"), _request_close, [], "Y")
	add_child(shell.root)
	_body = shell.body

	_summary = PanelTheme.make_subtitle("")
	_body.add_child(_summary)

	_empty = PanelTheme.make_description()
	_empty.text = tr(
		"No milestones catalog yet. Keep tending the tank — your first "
		+ "trophy is one good week away.")
	_empty.visible = false
	_body.add_child(_empty)

	_groups = VBoxContainer.new()
	_groups.add_theme_constant_override("separation", PanelTheme.SPACE_3)
	_groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_groups)


# Rebuild the list. Omit args to pull the latest sample from SteamService.
func refresh(stats: Dictionary = {}, extra: Dictionary = {},
		unlocked: Dictionary = {}, dates: Dictionary = {}) -> void:
	if _groups == null:
		return
	var rows: Array[Dictionary] = []
	var unl: Dictionary = unlocked
	var ach: SteamAchievements = _achievements()
	# Always prefer the live banked set when the caller omitted unlocked —
	# passing stats alone must not paint every trophy as locked.
	if unl.is_empty() and ach != null:
		unl = ach.unlocked_set()
	if stats.is_empty() and unlocked.is_empty():
		if ach != null:
			rows = ach.milestone_rows()
			unl = ach.unlocked_set()
		else:
			rows = Milestones.rows({}, {}, unl)
	else:
		rows = Milestones.rows(stats, extra, unl)
	var date_map: Dictionary = dates if not dates.is_empty() else unlock_dates
	if date_map.is_empty() and ach != null:
		date_map = ach.unlock_dates_map()
	if date_map.is_empty():
		date_map = unlock_dates_from_notifications(_notification_store())
	# Keep the panel's cache warm for subsequent refreshes / toast opens.
	if not date_map.is_empty():
		unlock_dates = date_map.duplicate()
	_render(rows, unl, date_map)


func _render(rows: Array[Dictionary], unlocked: Dictionary,
		date_map: Dictionary) -> void:
	_summary.text = Milestones.summary_label(unlocked)
	# Empty copy is for a missing catalogue, not "zero earned" — locked cards
	# are the goals list, so they must not sit under "No milestones yet".
	_empty.visible = rows.is_empty()
	_groups.visible = not rows.is_empty()
	for c in _groups.get_children():
		c.free()
	if rows.is_empty():
		var none := PanelTheme.make_description()
		none.text = tr("Milestones could not be loaded.")
		_groups.visible = true
		_groups.add_child(none)
		_empty.visible = false
		PanelTheme.fit_panel_content(self)
		return
	var last_group := ""
	for row in rows:
		var group_name: String = String(row.get("group", ""))
		if group_name != last_group:
			last_group = group_name
			_groups.add_child(PanelTheme.make_section(tr(group_name)))
		_groups.add_child(_milestone_card(row, date_map))
	PanelTheme.fit_panel_content(self)


func _milestone_card(row: Dictionary, date_map: Dictionary) -> PanelContainer:
	var earned: bool = bool(row.get("earned", false))
	var title: String = String(row.get("title", ""))
	var mark: String = "★ " if earned else "○ "
	var card: PanelContainer = PanelTheme.panel_card(mark + title)
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	if not earned:
		card.modulate = Color(1, 1, 1, 0.72)
	var body: VBoxContainer = PanelTheme.panel_card_body(card)
	if body == null:
		return card

	var desc := PanelTheme.make_description()
	desc.text = String(row.get("desc", ""))
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(desc)

	var status := PanelTheme.make_description()
	status.text = _status_line(row, date_map)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if earned:
		PanelTheme.paint_fg(status, "value")
	body.add_child(status)

	if not earned:
		var frac: float = float(row.get("fraction", 0.0))
		if frac > 0.001:
			body.add_child(_progress_bar(frac))
	return card


func _status_line(row: Dictionary, date_map: Dictionary) -> String:
	if not bool(row.get("earned", false)):
		return Milestones.row_label(row)
	var api: String = String(row.get("api_name", ""))
	if date_map.has(api):
		return "%s · %s" % [tr("Earned"), format_earned_date(int(date_map[api]))]
	return Milestones.row_label(row)


static func _progress_bar(fraction: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(fraction, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, PanelTheme.SPACE_2)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.focus_mode = Control.FOCUS_NONE
	var track := PanelTheme.flat_box()
	track.bg_color = PanelTheme.HUD_BG
	track.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	bar.add_theme_stylebox_override("background", track)
	var fill := PanelTheme.flat_box()
	fill.bg_color = PanelTheme.PRIMARY_BG
	fill.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func format_earned_date(unix_ts: int) -> String:
	if unix_ts <= 0:
		return ""
	var now: int = int(Time.get_unix_time_from_system())
	if NotificationsPanel.day_key(unix_ts) == NotificationsPanel.day_key(now):
		return tr("today")
	if NotificationsPanel.day_key(unix_ts) == NotificationsPanel.day_key(now - 86400):
		return tr("yesterday")
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	var month_i: int = clampi(int(d["month"]) - 1, 0, _MONTHS.size() - 1)
	return "%d %s %d" % [int(d["day"]), tr(_MONTHS[month_i]), int(d["year"])]


# Map milestone notifications ("Milestone — {title}") back to api_name -> ts.
# Prefer meta.api_name when present so locale/title drift cannot break dates.
static func unlock_dates_from_notifications(notifications: Array) -> Dictionary:
	var out: Dictionary = {}
	for item in notifications:
		if not (item is Dictionary):
			continue
		var n: Dictionary = item
		if String(n.get("kind", "")) != "milestone":
			continue
		var ts: int = int(n.get("ts", 0))
		if ts <= 0:
			continue
		var api_name: String = ""
		var meta: Variant = n.get("meta", {})
		if meta is Dictionary:
			api_name = String((meta as Dictionary).get("api_name", ""))
		if api_name.is_empty():
			var headline: String = String(n.get("title", ""))
			if not headline.begins_with(_MILESTONE_PREFIX):
				continue
			var ach_title: String = headline.substr(_MILESTONE_PREFIX.length())
			for def in SteamStats.ACHIEVEMENTS:
				if String(def.get("title", "")) != ach_title:
					continue
				api_name = String(def.get("api_name", ""))
				break
		if api_name.is_empty():
			continue
		if not out.has(api_name) or ts < int(out[api_name]):
			out[api_name] = ts
	return out


func close_panel() -> void:
	visible = false


# VISUAL_TRUTH_500 #433 — milestone toasts land in the trophy room.
func open_from_toast() -> void:
	if main_ref != null and is_instance_valid(main_ref) \
			and main_ref.has_method("open_milestones_panel"):
		main_ref.call("open_milestones_panel")
	else:
		visible = true
		refresh()


static func attach_toast_deeplink(toast_btn: BaseButton, open_milestones: Callable) -> void:
	if toast_btn == null or not is_instance_valid(toast_btn):
		return
	if not open_milestones.is_valid():
		return
	# Label/tooltip only — Toast already connects pressed → action → dismiss.
	# A second pressed handler would open the panel twice.
	toast_btn.text = TranslationServer.translate("Trophies")
	toast_btn.tooltip_text = TranslationServer.translate("Open milestones")


func _request_close() -> void:
	if main_ref != null and is_instance_valid(main_ref) \
			and main_ref.has_method("close_milestones_panel"):
		main_ref.call("close_milestones_panel")
	else:
		close_panel()


func _achievements() -> SteamAchievements:
	var svc: Node = AppServices.steam_service() \
			if Engine.get_main_loop() is SceneTree else null
	if svc == null or svc.get("achievements") == null:
		return null
	var ach: Variant = svc.achievements
	return ach as SteamAchievements if ach is SteamAchievements else null


func _notification_store() -> Array:
	if main_ref == null or not is_instance_valid(main_ref):
		return []
	var raw: Variant = main_ref.get("_notifications")
	return raw as Array if raw is Array else []
