# Achievements / milestones list (VISUAL_TRUTH_500 #432).
#
# Thin view over Milestones.rows() — the same contract SteamAchievements
# uses, so the trophy room cannot drift from the overlay. Progress and
# earned dates come from the live stats sample plus optional unlock
# timestamps (notification history or a future persisted map).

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
	var shell: Dictionary = PanelTheme.make_panel_shell(tr("Milestones"), _request_close)
	add_child(shell.root)
	_body = shell.body

	_summary = PanelTheme.make_subtitle("")
	_body.add_child(_summary)

	_empty = PanelTheme.make_description()
	_empty.text = tr(
		"No milestones yet. Keep tending the tank — your first trophy is one "
		+ "good week away.")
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
	if stats.is_empty() and unl.is_empty():
		var ach: SteamAchievements = _achievements()
		if ach != null:
			rows = ach.milestone_rows()
			unl = ach.unlocked_set()
		else:
			rows = Milestones.rows({}, {}, {})
	else:
		rows = Milestones.rows(stats, extra, unl)
	var date_map: Dictionary = dates if not dates.is_empty() else unlock_dates
	if date_map.is_empty():
		date_map = unlock_dates_from_notifications(_notification_store())
	_render(rows, unl, date_map)


func _render(rows: Array[Dictionary], unlocked: Dictionary,
		date_map: Dictionary) -> void:
	_summary.text = Milestones.summary_label(unlocked)
	_empty.visible = Milestones.earned_count(unlocked) == 0
	for c in _groups.get_children():
		c.queue_free()
	if rows.is_empty():
		var none := PanelTheme.make_description()
		none.text = tr("Milestones could not be loaded.")
		_groups.add_child(none)
		return
	var last_group := ""
	for row in rows:
		var group_name: String = String(row.get("group", ""))
		if group_name != last_group:
			last_group = group_name
			_groups.add_child(PanelTheme.make_section(group_name))
		_groups.add_child(_milestone_card(row, date_map))


func _milestone_card(row: Dictionary, date_map: Dictionary) -> PanelContainer:
	var earned: bool = bool(row.get("earned", false))
	var title: String = String(row.get("title", ""))
	var card: PanelContainer = PanelTheme.panel_card(title)
	var body: VBoxContainer = PanelTheme.panel_card_body(card)
	if body == null:
		return card

	var desc := PanelTheme.make_description()
	desc.text = String(row.get("desc", ""))
	body.add_child(desc)

	var status := PanelTheme.make_description()
	status.text = _status_line(row, date_map)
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
	var track := StyleBoxFlat.new()
	track.bg_color = PanelTheme.HUD_BG
	track.set_corner_radius_all(PanelTheme.CORNER_CHIP)
	bar.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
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
	return "%d %s %d" % [int(d["day"]), _MONTHS[month_i], int(d["year"])]


# Map milestone notifications ("Milestone — {title}") back to api_name -> ts.
static func unlock_dates_from_notifications(notifications: Array) -> Dictionary:
	var out: Dictionary = {}
	for item in notifications:
		if not (item is Dictionary):
			continue
		var n: Dictionary = item
		if String(n.get("kind", "")) != "milestone":
			continue
		var headline: String = String(n.get("title", ""))
		if not headline.begins_with(_MILESTONE_PREFIX):
			continue
		var ach_title: String = headline.substr(_MILESTONE_PREFIX.length())
		var ts: int = int(n.get("ts", 0))
		if ts <= 0:
			continue
		for def in SteamStats.ACHIEVEMENTS:
			if String(def.get("title", "")) != ach_title:
				continue
			var api_name: String = String(def.get("api_name", ""))
			if api_name.is_empty():
				break
			if not out.has(api_name) or ts < int(out[api_name]):
				out[api_name] = ts
			break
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
	toast_btn.text = TranslationServer.translate("Trophies")
	toast_btn.tooltip_text = TranslationServer.translate("Open milestones")
	toast_btn.pressed.connect(func() -> void:
		open_milestones.call()
	)


func _request_close() -> void:
	if main_ref != null and is_instance_valid(main_ref) \
			and main_ref.has_method("close_milestones_panel"):
		main_ref.call("close_milestones_panel")
	else:
		close_panel()


func _achievements() -> SteamAchievements:
	var svc: Node = Engine.get_main_loop().root.get_node_or_null("SteamService") \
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