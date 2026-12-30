extends SceneTree
## 把 level_editor.tscn 按真实节点位置渲染成一张图（= 编辑器里的画面），
## 用于和游戏 --shot 的截图做像素对比，定位"导出后位置不一样"。
## 用法：Godot --path . --script res://tools/_shot_editor.gd

func _initialize() -> void:
	call_deferred("_run")


func _arg(key: String, dflt: String) -> String:
	var pre := "--" + key + "="
	for a in OS.get_cmdline_user_args():
		if a.begins_with(pre):
			return a.substr(pre.length())
	return dflt


func _run() -> void:
	var ps: PackedScene = load(_arg("scene", "res://scenes/editor/level_editor.tscn"))
	var n: Node2D = ps.instantiate()
	root.add_child(n)
	await process_frame
	await process_frame

	var tiles: TileMapLayer = n.get_node_or_null("GroundTiles")
	var grid: Node2D = n.get_node_or_null("GridOverlay")
	var props: Node2D = n.get_node_or_null("Props")
	if props != null:
		props.y_sort_enabled = true
	# --nogrid：藏掉编辑器自己的橙色格线，便于和游戏截图做无干扰对比
	# 注意：`in` 是整元素相等，必须带 `--`，写 "nogrid" 永远为 false。
	if "--nogrid" in OS.get_cmdline_user_args():
		if grid != null:
			grid.visible = false
			grid.set_process(false)

	var used := Rect2i(0, 0, 1, 1)
	if tiles != null:
		used = tiles.get_used_rect()
	var x0 := used.position.x
	var y0 := used.position.y
	var x1 := used.position.x + used.size.x - 1
	var y1 := used.position.y + used.size.y - 1
	var corners := [
		Vector2((x0 - y0) * 32.0, (x0 + y0) * 16.0),
		Vector2((x1 - y0) * 32.0, (x1 + y0) * 16.0),
		Vector2((x0 - y1) * 32.0, (x0 + y1) * 16.0),
		Vector2((x1 - y1) * 32.0, (x1 + y1) * 16.0),
	]
	var mn: Vector2 = corners[0]
	var mx: Vector2 = corners[0]
	for c in corners:
		mn = Vector2(minf(mn.x, c.x), minf(mn.y, c.y))
		mx = Vector2(maxf(mx.x, c.x), maxf(mx.y, c.y))
	mn -= Vector2(64, 200)
	mx += Vector2(64, 64)

	var cam := Camera2D.new()
	cam.name = "DumpCam"
	n.add_child(cam)
	cam.make_current()
	# ⚠️ 必须用**项目基准视口**（640×400），不能用 root.size（= 窗口 1280×800）。
	# project.godot 里 stretch=canvas_items + 2 倍整数缩放，root.size 给的是窗口尺寸，
	# 拿它算 zoom 会让画面比游戏里大一倍（相机 zoom 再乘 2 倍 stretch）——以前的对账图
	# 因此总是"放太大、地图被裁掉半张"，看着像是两张不同的地图。
	var vp := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width")),
		float(ProjectSettings.get_setting("display/window/size/viewport_height")))
	var z: float = minf(vp.x / (mx.x - mn.x), vp.y / (mx.y - mn.y))
	cam.zoom = Vector2(z, z)
	cam.position = (mn + mx) * 0.5
	cam.position_smoothing_enabled = false

	# --zoom=N：固定缩放（看细节用）；--center=gx,gy：把镜头对准某格
	var zarg := _arg("zoom", "")
	if zarg != "":
		var zz := float(zarg)
		cam.zoom = Vector2(zz, zz)
	var carg := _arg("center", "")
	if carg != "":
		var parts := carg.split(",")
		if parts.size() == 2:
			var gx := float(parts[0])
			var gy := float(parts[1])
			cam.position = Vector2((gx - gy) * 32.0, (gx + gy) * 16.0)

	# --select=名字：把该物件设为"选中"，让 GridOverlay 画出占用格青色高亮
	var sel := _arg("select", "")
	if sel != "" and grid != null and props != null:
		var target := props.get_node_or_null(NodePath(sel))
		if target is Node2D:
			grid.set("_sel_node", target)
			grid.queue_redraw()
			var cells: Array = grid.call("footprint_cells", target)
			print("[ED] cells=", cells.size(), " first=", cells[0] if cells.size() > 0 else "?", " last=", cells[cells.size() - 1] if cells.size() > 0 else "?")
			print("[ED] select=", sel, " anchor=", (target as Node2D).position)

	# 打印每个物件的世界坐标，便于和游戏侧数值直接对
	var lines: Array[String] = []
	if props != null:
		for c in props.get_children():
			if not (c is Node2D):
				continue
			var names: Array[String] = []
			for ch in c.get_children():
				if ch is Sprite2D:
					var s2 := ch as Sprite2D
					names.append("%s@%s scale=%s" % [ch.name, str(s2.global_position), str(s2.scale)])
			lines.append("%s pos=%s sprite=%s" % [c.name, str((c as Node2D).global_position), " | ".join(names)])
	for l in lines:
		print("[ED]", l)
	print("[ED] used_rect=", used, " tiles_pos=", (tiles.position if tiles != null else Vector2.ZERO),
		" grid_pos=", (grid.position if grid != null else Vector2.ZERO))

	if "--dump-ground" in OS.get_cmdline_user_args() and tiles != null:
		var cnt := {}
		var sc: Array[String] = []
		for c in tiles.get_used_cells():
			var a: Vector2i = tiles.get_cell_atlas_coords(c)
			cnt[str(a)] = int(cnt.get(str(a), 0)) + 1
			if a.y == 8 and a.x <= 3:
				sc.append("%d,%d" % [c.x, c.y])
		print("[GROUND] atlas=", cnt)
		print("[GROUND] S=", " ".join(sc))
		quit()
		return

	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://render")
	var out_path := _arg("out", "res://render/editor_view.png")
	var err := img.save_png(out_path)
	print("EDITOR SHOT ", out_path, " err=", err, " size=", img.get_width(), "x", img.get_height())
	quit()
