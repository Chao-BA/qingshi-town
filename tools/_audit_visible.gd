extends SceneTree
## 穿模审计（渲染级）：把角色放到每个可走格，真截图比对"角色像素有没有被挡住"。
##
## 为什么不用几何判定：玩家和物件的绘制先后由 y-sort 决定，物件又是"一整张贴图"
## 一次性画完（墙面/屋檐/柱子在同一张图里），几何上"有没有重叠"跟"最后是不是真的
## 被盖住"不是一回事。这套 bug 已经踩过三次（石头、房子背面、廊下穿模），
## 唯一可靠的判据就是：同一格各渲一张，看角色的轮廓像素还在不在。
##
## 判定方法（每格 4 张图）：
##   A 物件显示 + 角色显示      B 物件显示 + 角色隐藏
##   C 物件隐藏 + 角色显示      D 物件隐藏 + 角色隐藏
##   角色轮廓 = C 与 D 不同的像素
##   被挡住   = 轮廓里 A 与 B 相同的像素（角色画了但看不见）
##
## 用法：Godot --headless --path . --script res://tools/_audit_visible.gd [-- --all]
##   默认只扫"建筑周围 2 格内"的可走格（跑得快，覆盖出问题的区域）
##   --all 扫全部 491 个可走格（慢，几分钟）

var game
var near_only := true
var _last_box := Rect2i()


func _init() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 30:
		await process_frame
	# 相机平滑会让两张截图之间画面还在飘，差分就全乱了：审计期间关掉，每格硬设相机位置
	if game.cam != null:
		game.cam.position_smoothing_enabled = false
	near_only = not OS.get_cmdline_user_args().has("--all")

	var total := 0
	var bad: Array = []
	var lifted: Array = []
	var worst := 0.0
	for y in game.MAPH:
		for x in game.MAPW:
			if not game.walkable(x, y):
				continue
			if near_only and not _near_building(x, y):
				continue
			total += 1
			game.from_tile = Vector2i(x, y)
			game.to_tile = Vector2i(x, y)
			game.player.position = Vector2(game.iso_x(x, y), game.iso_y(x, y))
			game._update_occlusion()
			if game.cam != null:
				game.cam.position = game.player.position
			if game.player.z_index != 0:
				lifted.append(Vector2i(x, y))
			var r := await _covered_ratio()
			worst = maxf(worst, r)
			if r > 0.15:
				bad.append({"tile": Vector2i(x, y), "cover": r, "box": _last_box})

	print("[visible] 扫描格 ", total, " 个；「角色像素被盖住 >15%」 ", bad.size(), " 处；最大 ", "%.0f%%" % (worst * 100.0))
	print("[visible] 抬到 z=1 的格 ", lifted.size(), " 个：", lifted)
	for b in bad:
		print("   格 ", b["tile"], "  被盖住 ", "%.0f%%" % (float(b["cover"]) * 100.0),
			"  遮挡像素包围盒 ", b["box"])
	quit()


## 这一格是否在某个多格物件（建筑）footprint 的两格外
func _near_building(x: int, y: int) -> bool:
	for p in game.props:
		if p.cells.size() < 2:
			continue
		for c in p.cells:
			if absi(c.x - x) <= 2 and absi(c.y - y) <= 2:
				return true
	return false


func _shot() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_root().get_texture().get_image()


func _cover_props(v: bool) -> void:
	for p in game.props:
		p.visible = v


func _covered_ratio() -> float:
	_cover_props(true)
	game.player.visible = true
	var a: Image = await _shot()
	game.player.visible = false
	var b: Image = await _shot()
	_cover_props(false)
	game.player.visible = true
	var c: Image = await _shot()
	game.player.visible = false
	var d: Image = await _shot()
	game.player.visible = true

	var w := a.get_width()
	var h := a.get_height()
	var n := 0
	var cov := 0
	var bx0 := 1e9
	var by0 := 1e9
	var bx1 := -1
	var by1 := -1
	for yy in range(0, h, 2):
		for xx in range(0, w, 2):
			var pc: Color = c.get_pixel(xx, yy)
			var pd: Color = d.get_pixel(xx, yy)
			if pc.is_equal_approx(pd):
				continue                     # 这一像素不是角色
			n += 1
			if a.get_pixel(xx, yy).is_equal_approx(b.get_pixel(xx, yy)):
				cov += 1                     # 物件显示时这里没变化 = 角色被盖住
				bx0 = mini(bx0, xx); by0 = mini(by0, yy)
				bx1 = maxi(bx1, xx); by1 = maxi(by1, yy)
	if bx1 < 0:
		_last_box = Rect2i()
	else:
		_last_box = Rect2i(int(bx0), int(by0), int(bx1 - bx0), int(by1 - by0))
	return float(cov) / maxf(1.0, float(n))
