extends SceneTree
# 走动中的主角截图（默认 --shot 只拍站立帧，看不到步行动画）。
# 用法：
#   "$Godot" --path . --script res://tools/_shot_walk.gd -- --dir=e --mt=0.5 --out=res://render/walk.png
#   --dir  n/s/e/w/ne/nw/se/sw 或 grid:dx,dy；--mt 0.0~0.95 拍哪一帧；--at=gx,gy 起始格
# 会真实走一步（_try_step），等 mt 到目标值再截，走的是游戏里同一套朝向/换帧代码。

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir_s := "e"
	var mt_target := 0.45
	var out := "res://render/walk.png"
	var at := Vector2i(-1, -1)
	for a in args:
		if a.begins_with("--dir="):
			dir_s = a.substr(6)
		elif a.begins_with("--mt="):
			mt_target = float(a.substr(5))
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			var p := a.substr(5).split(",")
			if p.size() >= 2:
				at = Vector2i(int(p[0]), int(p[1]))

	var d := _parse_dir(dir_s)
	var ps := load("res://main.tscn") as PackedScene
	var m := ps.instantiate()
	root.add_child(m)
	await process_frame
	await process_frame

	if at.x >= 0:
		m.px = at.x
		m.py = at.y
		m.from_tile = at
		m.player.position = m.tile_center(at.x, at.y)

	# 走一步 → 直接把 mt 摆到目标值（走的是游戏里同一套 _update_player_pos / _set_player_frame）
	m._try_step(d)
	await process_frame
	m.mt = clampf(mt_target, 0.0, 0.99)
	m._update_player_pos(m.mt)
	m._set_player_frame(int(m.mt * float(m.PLAYER_FRAMES)))
	await process_frame
	if m.cam != null:
		m.cam.position = m.player.position
		m.cam.reset_smoothing()

	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(out)
	print("[WALK] dir=", dir_s, " grid=", d, " mt=", "%.2f" % m.mt,
		" facing=", m.player_facing, " flip=", m.player_flip, " spriteFlip=", m.player_sprite.flip_h, " region=", (m.player_sprite.texture as AtlasTexture).region, " err=", err)
	quit()


func _parse_dir(s: String) -> Vector2i:
	match s:
		"n": return Vector2i(0, -1)
		"s": return Vector2i(0, 1)
		"e": return Vector2i(1, 0)
		"w": return Vector2i(-1, 0)
		"ne": return Vector2i(1, -1)
		"nw": return Vector2i(-1, -1)
		"se": return Vector2i(1, 1)
		"sw": return Vector2i(-1, 1)
	if s.begins_with("grid:"):
		var p := s.substr(5).split(",")
		if p.size() >= 2:
			return Vector2i(int(p[0]), int(p[1]))
	return Vector2i(1, 0)
