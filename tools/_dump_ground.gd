extends SceneTree
## 把搭图场景里的地表逐格还原成字符行，用来和 layout 的 rows 做逐格比对。
## 用法：Godot --headless --path . --script res://tools/_dump_ground.gd -- --scene=res://scenes/editor/level_editor_v2.tscn

func _initialize() -> void:
	call_deferred("_run")


func _arg(key: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + key + "="):
			return a.substr(key.length() + 3)
	return def


func _run() -> void:
	var ps: PackedScene = load(_arg("scene", "res://scenes/editor/level_editor_v2.tscn"))
	var n: Node2D = ps.instantiate()
	root.add_child(n)
	await process_frame

	var tiles: TileMapLayer = n.get_node_or_null("GroundTiles")
	if tiles == null:
		print("[GROUND] 找不到 GroundTiles")
		quit(1)
		return
	var used: Rect2i = tiles.get_used_rect()
	print("[GROUND] rect=", used)
	for y in range(used.position.y, used.position.y + used.size.y):
		var line := ""
		for x in range(used.position.x, used.position.x + used.size.x):
			line += String(n.call("_char_for_atlas", tiles.get_cell_atlas_coords(Vector2i(x, y))))
		print("[GROUND] ", y, " ", line)
	quit()
