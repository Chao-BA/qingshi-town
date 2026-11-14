extends SceneTree
## 探测 Godot 等距 TileMapLayer 的坐标映射与绘制原点
## 用法：godot --headless --path . --script res://tools/probe_tilemap.gd

func _initialize() -> void:
	for layout in [TileSet.TILE_LAYOUT_DIAMOND_DOWN, TileSet.TILE_LAYOUT_DIAMOND_RIGHT,
			TileSet.TILE_LAYOUT_STACKED, TileSet.TILE_LAYOUT_STAIRS_RIGHT]:
		var ts := TileSet.new()
		ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
		ts.tile_layout = layout
		ts.tile_size = Vector2i(64, 32)
		var layer := TileMapLayer.new()
		layer.tile_set = ts
		root.add_child(layer)
		print("--- layout=", layout, " ---")
		for c in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(15, 0), Vector2i(0, 15)]:
			print("  ", c, " -> ", layer.map_to_local(c))
		print("  local_to_map(32,16) = ", layer.local_to_map(Vector2(32, 16)))
		print("  local_to_map(0,0)   = ", layer.local_to_map(Vector2.ZERO))
		layer.queue_free()
	quit()
