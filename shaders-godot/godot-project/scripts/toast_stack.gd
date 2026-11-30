class_name ToastStack
extends RefCounted

# Lays out live toasts in their layer (messaging pass).
#
# The old stacking maths was `layer_h - (index + 1) * 74.0` — a hardcoded
# 74 px per toast. Any toast whose body wrapped to two lines was taller than
# that and overlapped its neighbour. Toasts now report their real height and
# the stack reads it, so a tall one simply pushes the rest up.
#
# Kept as a static helper on the layer rather than a Node: there is one
# toast layer, it is owned by main, and this only needs to reposition
# children.

const GAP: float = 6.0
# Never let the stack run off the top of its layer; older toasts past this
# are dismissed rather than drawn out of bounds.
const MAX_VISIBLE: int = 3


# Reposition every live toast, newest at the bottom. Returns how many are
# currently live (not dismissing).
static func relayout(layer: Control) -> int:
	if layer == null or not is_instance_valid(layer):
		return 0
	var live: Array[Toast] = []
	for child in layer.get_children():
		var t := child as Toast
		if t == null or not is_instance_valid(t):
			continue
		# Re-hug EVERY toast, including one on its way out: a dismissing
		# toast is still on screen for half a second, and skipping it left
		# trimmed toasts drawn at their un-shrunk size while they faded.
		t.custom_minimum_size.x = PanelTheme.TOAST_STACK_W - 8.0
		t.size.x = t.custom_minimum_size.x
		t.reset_size()
		if not t.is_dismissing():
			live.append(t)
	var layer_h: float = layer.size.y
	if layer_h < 1.0:
		layer_h = PanelTheme.TOAST_STACK_H
	# Newest last in child order; stack upward from the bottom.
	var y: float = layer_h
	for i in range(live.size() - 1, -1, -1):
		var t: Toast = live[i]
		# Re-hug content before measuring: a toast that was stretched by its
		# parent would otherwise report a height far larger than it draws.
		# Width first, then shrink: reset_size() would otherwise discard the
		# width and the autowrap body would re-measure at zero.
		t.custom_minimum_size.x = PanelTheme.TOAST_STACK_W - 8.0
		t.size.x = t.custom_minimum_size.x
		t.reset_size()
		var h: float = maxf(t.get_combined_minimum_size().y, 24.0)
		y -= h
		# Only animate the shuffle for toasts already settled, so a new one
		# still plays its own entrance.
		t.place(y)
		var newest: bool = i == live.size() - 1
		t.pivot_offset = Vector2(t.size.x * 0.5, t.size.y)
		t.scale = Vector2.ONE if newest else Vector2(0.92, 0.92)
		y -= GAP
	return live.size()


# Trim the oldest toasts down to MAX_VISIBLE. Older ones are dismissed
# rather than left to stack off-screen.
static func trim(layer: Control) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	var live: Array[Toast] = []
	for child in layer.get_children():
		var t := child as Toast
		if t != null and is_instance_valid(t) and not t.is_dismissing():
			live.append(t)
	var excess: int = live.size() - MAX_VISIBLE
	for i in maxi(0, excess):
		live[i].dismiss()


# Add a toast to the layer and wire its lifecycle into the stack.
static func present(layer: Control, cfg: Dictionary) -> Toast:
	if not is_instance_valid(layer) or not layer.is_inside_tree() or layer.is_queued_for_deletion():
		return null
	var t: Toast = Toast.create(cfg)
	var chime: String = "chime_info"
	if t.level == Toast.Level.GOOD:
		chime = "chime_good"
	elif t.level == Toast.Level.WARN or t.level == Toast.Level.CRITICAL:
		chime = "chime_care"
	preload("res://scripts/ui_sfx.gd").play(chime)
	layer.add_child(t)
	t.dismissed.connect(func(_x): relayout(layer))
	trim(layer)
	# The layer is a plain Control, not a Container - it has no queue_sort.
	# _deferred_relayout is what actually places the toast, two frames on.
	_deferred_relayout(layer)
	return t


static func _deferred_relayout(layer: Control) -> void:
	if not is_instance_valid(layer) or not layer.is_inside_tree():
		return
	# Do not retain a Node argument across suspension: teardown can free the
	# layer before either frame resumes.
	var layer_ref: WeakRef = weakref(layer)
	var tree: SceneTree = layer.get_tree()
	await tree.process_frame
	await tree.process_frame
	var live_layer := layer_ref.get_ref() as Control
	if is_instance_valid(live_layer) and live_layer.is_inside_tree() and not live_layer.is_queued_for_deletion():
		relayout(live_layer)
