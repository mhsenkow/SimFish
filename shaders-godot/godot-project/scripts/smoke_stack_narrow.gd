extends SceneTree

# BEAUTY_2000 1797 — a panel sits above a toast.
# BEAUTY_2000 1798 — a narrow window keeps the shelf to one column.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_stack_narrow")
	t.check(PanelTheme.stacking_sane(), "panels stay above toasts")
	t.check(PanelTheme.Z_FLYOUT > PanelTheme.Z_CENTRE_TOAST, "a flyout covers a toast")
	t.check(PanelTheme.Z_CENTRE_TOAST > PanelTheme.Z_STACK, "a centre toast still clears the stack")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("MOBILE_NARROW_W"), "a narrow window is noticed")
	t.check(menu.contains("cols = 1"), "a narrow shelf is one column")
	quit(t.finish())
