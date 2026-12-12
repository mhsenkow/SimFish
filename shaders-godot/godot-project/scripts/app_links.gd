# Shared URLs and a small "Info & links" popup used from the tank menu and
# in-game System rail.
class_name AppLinks
extends RefCounted

const GITHUB_REPO := "https://github.com/mhsenkow/SimFish"
const GITHUB_ISSUES := "https://github.com/mhsenkow/SimFish/issues"
const GITHUB_PAGES := "https://mhsenkow.github.io/SimFish/"


static func open_repo() -> void:
	OS.shell_open(GITHUB_REPO)


static func open_issues() -> void:
	OS.shell_open(GITHUB_ISSUES)


static func open_pages() -> void:
	OS.shell_open(GITHUB_PAGES)


static func show_info_popup(parent: Node) -> void:
	if parent == null:
		return
	var existing: Node = parent.get_node_or_null("InfoPopup")
	if existing != null and is_instance_valid(existing):
		existing.queue_free()
		return
	var root := PanelTheme.make_modal_root(parent, 500, Callable(), PackedStringArray(["Close", "Open project website"]))
	var overlay: Control = root["overlay"]
	# Named so main.gd's Esc chain and camera gate can find it.
	overlay.name = "InfoPopup"
	var scrim: ColorRect = root["scrim"]
	scrim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			overlay.queue_free())
	var center: CenterContainer = root["center"]

	var panel := PanelContainer.new()
	PanelTheme.apply_modal_chrome(panel)
	var vp_size: Vector2 = parent.get_viewport().get_visible_rect().size \
			if parent.get_viewport() != null else Vector2(1280.0, 720.0)
	PanelTheme.layout_modal_panel(panel, vp_size, 480.0, 340.0, 0.90, 0.85)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	# House header: title + × (Close used to be a plain button at the end).
	vb.add_child(PanelTheme.make_panel_header("walstad loom", func(): overlay.queue_free()))
	vb.add_child(PanelTheme.make_rule())

	var body := PanelTheme.make_description()
	# Static context — Object.tr() is instance-only; use TranslationServer.
	body.text = TranslationServer.translate(
		"Generative pixel-art Walstad aquarium. Source is on GitHub; report bugs and read install notes on the project site.")
	body.add_theme_font_size_override("font_size", PanelTheme.SIZE_BODY)
	vb.add_child(body)

	var site_btn := PanelTheme.make_secondary_button("")
	site_btn.text = TranslationServer.translate("Open project website")
	site_btn.tooltip_text = GITHUB_PAGES
	site_btn.custom_minimum_size = Vector2(0, 44)
	site_btn.pressed.connect(func():
		open_pages()
		overlay.queue_free())
	vb.add_child(site_btn)

	var issues_btn := PanelTheme.make_secondary_button("")
	issues_btn.text = TranslationServer.translate("Report an issue on GitHub")
	issues_btn.tooltip_text = GITHUB_ISSUES
	issues_btn.custom_minimum_size = Vector2(0, 44)
	issues_btn.pressed.connect(func():
		open_issues()
		overlay.queue_free())
	vb.add_child(issues_btn)

	var repo_btn := PanelTheme.make_ghost_button("")
	repo_btn.text = TranslationServer.translate("View source repository")
	repo_btn.tooltip_text = GITHUB_REPO
	repo_btn.custom_minimum_size = Vector2(0, 40)
	repo_btn.pressed.connect(func():
		open_repo()
		overlay.queue_free())
	vb.add_child(repo_btn)

