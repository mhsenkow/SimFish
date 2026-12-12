extends SceneTree

# JOB-19-P1: is_any_panel_open must count registered column panels
# (mind/chronicle/residents/camera_views), not only legacy side/modal slots.


func _initialize() -> void:
	await process_frame
	var failed: Array[String] = []
	var mgr: UiPanelManager = UiPanelManager.new()
	mgr.setup(root)

	var mind := PanelContainer.new()
	mind.name = "MindPanel"
	mind.visible = false
	root.add_child(mind)
	mgr.register(UiPanelManager.PANEL_MIND, mind, HudLayout.LEFT_COLUMN)

	var chronicle := PanelContainer.new()
	chronicle.name = "ChroniclePanel"
	chronicle.visible = false
	root.add_child(chronicle)
	mgr.register(UiPanelManager.PANEL_CHRONICLE, chronicle, HudLayout.LEFT_COLUMN)

	var residents := PanelContainer.new()
	residents.name = "ResidentsPanel"
	residents.visible = false
	root.add_child(residents)
	mgr.register(UiPanelManager.PANEL_RESIDENTS, residents, HudLayout.LEFT_COLUMN)

	var camera := PanelContainer.new()
	camera.name = "CameraViewsPanel"
	camera.visible = false
	root.add_child(camera)
	mgr.register(UiPanelManager.PANEL_CAMERA_VIEWS, camera, HudLayout.RIGHT_COLUMN)

	TestSupport.check(failed, not mgr.is_any_panel_open(),
		"no registered panel visible → is_any_panel_open false")

	for entry in [
			{"id": UiPanelManager.PANEL_MIND, "c": mind},
			{"id": UiPanelManager.PANEL_CHRONICLE, "c": chronicle},
			{"id": UiPanelManager.PANEL_RESIDENTS, "c": residents},
			{"id": UiPanelManager.PANEL_CAMERA_VIEWS, "c": camera},
		]:
		var c: Control = entry["c"] as Control
		c.visible = true
		await process_frame
		TestSupport.check(failed, mgr.is_any_panel_open(),
			"%s open → is_any_panel_open true" % entry["id"])
		TestSupport.check(failed, mgr.is_open(String(entry["id"])),
			"%s open → is_open true" % entry["id"])
		c.visible = false
		await process_frame
		TestSupport.check(failed, not mgr.is_any_panel_open(),
			"%s closed → is_any_panel_open false" % entry["id"])

	# Legacy side slot still counts.
	var settings := PanelContainer.new()
	settings.name = "SettingsPanel"
	settings.visible = false
	root.add_child(settings)
	mgr.register(UiPanelManager.SIDE_SETTINGS, settings, HudLayout.RIGHT_COLUMN)
	settings.visible = true
	await process_frame
	TestSupport.check(failed, mgr.is_any_panel_open(),
		"settings open → is_any_panel_open true")
	settings.visible = false
	await process_frame

	quit(TestSupport.report("smoke_is_any_panel_open", failed))
