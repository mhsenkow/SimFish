extends SceneTree

# BEAUTY_2000 1764 — the family tree draws a small portrait for each name.
# BEAUTY_2000 1765 — creature colours snap to a safe palette, and the preview updates.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_lineage_portrait")
	var tree: String = FileAccess.get_file_as_string("res://scripts/lineage_tree_view.gd")
	var creator: String = FileAccess.get_file_as_string("res://scripts/creature_creator.gd")
	t.check(tree.contains("func _portrait_color"), "each name has a portrait colour")
	t.check(tree.contains("draw_circle(spot, 7.0"), "the portrait is drawn on the tree")
	var fish: Color = LineageTreeView._portrait_color({"organism_type": "fish"})
	var plant: Color = LineageTreeView._portrait_color({"organism_type": "plant"})
	t.check(fish != plant, "a fish and a plant do not share a portrait")
	t.check(creator.contains("func _nearest_palette"), "colours snap to a palette")
	t.check(creator.contains("_on_param_changed()"), "the live preview still updates")
	quit(t.finish())
