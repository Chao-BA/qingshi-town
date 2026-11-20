extends SceneTree
## 验证网格覆盖范围是否等于地表外接框（含负坐标）
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ps: PackedScene = load("res://scenes/editor/level_editor.tscn")
	var n: Node2D = ps.instantiate()
	root.add_child(n)
	await process_frame
	n.call("_sync_grid_size")
	await process_frame
	var tiles: TileMapLayer = n.get_node_or_null("GroundTiles")
	var grid: Node2D = n.get_node_or_null("GridOverlay")
	var used: Rect2i = tiles.get_used_rect()
	var mn: Vector2i = used.position
	var mx: Vector2i = used.position + used.size - Vector2i.ONE
	print("[GRID] 地表外接框 = (", mn.x, ",", mn.y, ") → (", mx.x, ",", mx.y, ")  尺寸 ", used.size)
	if grid != null:
		var ox: int = int(grid.get("map_ox"))
		var oy: int = int(grid.get("map_oy"))
		var w: int = int(grid.get("map_w"))
		var h: int = int(grid.get("map_h"))
		print("[GRID] 网格范围 = (", ox, ",", oy, ") → (", ox + w - 1, ",", oy + h - 1, ")  尺寸 ", w, "x", h)
		var ok: bool = (ox == mn.x and oy == mn.y and w == used.size.x and h == used.size.y)
		print("[GRID] 覆盖一致: ", "OK" if ok else "FAIL")
	else:
		print("[GRID] 找不到 GridOverlay")
	quit()
