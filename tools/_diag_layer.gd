extends SceneTree
## 诊断：把角色放到指定格，打印玩家与各物件的绘制层级关系
## 用法：Godot --headless --path . --script res://tools/_diag_layer.gd -- --tile=12,4

var game


func _init() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 30:
		await process_frame

	var tile := Vector2i(12, 4)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tile="):
			var v := a.substr(7).split(",")
			tile = Vector2i(int(v[0]), int(v[1]))

	game.from_tile = tile
	game.to_tile = tile
	game.player.position = Vector2(game.iso_x(tile.x, tile.y), game.iso_y(tile.x, tile.y))
	game._update_occlusion()
	for i in 3:
		await process_frame

	print("[diag] 格 ", tile, " 脚点 ", game.player.position)
	print("[diag] player.z_index=", game.player.z_index,
		"  entity_layer=", game.entity_layer.get_class(),
		" z=", game.entity_layer.z_index,
		" ysort=", game.entity_layer.y_sort_enabled)
	var par: Node = game.player.get_parent()
	print("[diag] player 父节点 ", par.name, "  ysort=", par.y_sort_enabled,
		"  z=", par.z_index, "  父的父=", par.get_parent().name)
	for p in game.props:
		var l: int = p.player_layer(game.player.position)
		if l == 0 and p.pixel_overlap(game.player.position) <= 0.0:
			continue
		print("[diag] prop ", p.data.get("name", "?"), " layer=", l,
			" z_index=", p.z_index, " 父=", p.get_parent().name,
			" occluded=", p.occluded, " covers=", p.covers_char(game.player.position),
			" blocking=", p.is_blocking_view(game.player.position),
			" overlap=", "%.3f" % p.pixel_overlap(game.player.position),
			" 世界pos=", p.global_position)
		for i in p.sprites.size():
			var s: Sprite2D = p.sprites[i]
			print("[diag]   sprite", i, " pos=", s.global_position, " scale=", s.scale,
				" tex=", s.texture.get_width(), "x", s.texture.get_height(),
				" mask=", p.mask_dims[i],
				" 头肩覆盖=", "%.3f" % p._covered_ratio(i, p._head_rect(game.player.position)))
	quit()
