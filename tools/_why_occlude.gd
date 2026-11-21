extends SceneTree
## 单点诊断：把角色放到指定格，打印某个物件为什么没触发渐隐
## 用法：Godot --headless --path . --script res://tools/_why_occlude.gd -- --tile=8,0 --prop=巨石

var game


func _init() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 30:
		await process_frame

	var tile := Vector2i(8, 0)
	var want := "巨石"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tile="):
			var v := a.substr(7).split(",")
			tile = Vector2i(int(v[0]), int(v[1]))
		if a.begins_with("--prop="):
			want = a.substr(7)

	game.from_tile = tile
	game.to_tile = tile
	game.player.position = Vector2(game.iso_x(tile.x, tile.y), game.iso_y(tile.x, tile.y))
	game._update_occlusion()
	var foot: Vector2 = game.player.position
	print("[why] 格 ", tile, "  脚点 ", foot, "  深度 ", foot.y / 16.0)

	for p in game.props:
		if String(p.data.get("name", "")) != want:
			continue
		print("[why] ", want, " 节点位置 ", p.global_position, "  screen_rect ", p.screen_rect())
		var body := foot + Vector2(0, -20)
		print("[why]   body 点 ", body, "  在矩形内=", p.screen_rect().has_point(body))
		print("[why]   角色精灵矩形 52x76 相交=", p.screen_rect().intersects(
			Rect2(foot + Vector2(-26, -76), Vector2(52, 76))))
		print("[why]   player_layer=", p.player_layer(foot),
			"  occluded=", p.occluded, "  is_blocking_view=", p.is_blocking_view(foot))
		print("[why]   fadeGap=", p.data.get("fadeGap", 1.5), "  cells=", p.cells)
		for s in p.sprites:
			var sr := Rect2(s.global_position, Vector2(
				float(s.texture.get_width()) * absf(s.scale.x),
				float(s.texture.get_height()) * absf(s.scale.y)))
			print("[why]   sprite rect ", sr)
		print("[why]   occluded=", p.occluded, " hole_strength=", p.hole_strength,
			" target=", p.target_strength, " hole_radius=", p.hole_radius, " mats=", p.mats.size())
		for i in p.mats.size():
			var s: Sprite2D = p.sprites[i]
			var hp = p.mats[i].get_shader_parameter("hole_px")
			var rp = p.mats[i].get_shader_parameter("radius_px")
			var st = p.mats[i].get_shader_parameter("strength")
			# 角色在"贴图像素坐标"里的位置（shader 用的就是这个口径）
			var expect: Vector2 = (foot + Vector2(0, -20) - s.global_position) / s.scale
			print("[why]    mat", i, " strength=", st, " radius_px=", rp,
				" hole_px=", hp, " 角色应在=", expect,
				" 偏差=", (Vector2(hp) - expect).length())
		# 逐格看深度条件
		for cell in p.cells:
			var sx := float(cell.x - cell.y) * 32.0
			var horiz: bool = body.x >= sx - 32.0 and body.x <= sx + 32.0
			print("[why]   格 ", cell, " sx=", sx, " 水平覆盖=", horiz,
				" 深度=", cell.x + cell.y, " 需要>=", foot.y / 16.0 + float(p.data.get("fadeGap", 1.5)))
	quit()
