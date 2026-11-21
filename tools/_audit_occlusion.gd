extends SceneTree
## 遮挡审计：把角色放到每一个可走格，用「贴图实际像素」判断头肩有没有被压住。
##   只覆盖矩形不算，必须真有不透明像素盖在角色头肩上、且该物件没有渐隐 ——
##   这就是「石头挡住人物、房子却正常渐隐」那类 bug 的机器判据。
## 用法：Godot --headless --path . --script res://tools/_audit_occlusion.gd

var game


func _init() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 30:
		await process_frame

	var bad: Array = []
	var total := 0
	for y in game.MAPH:
		for x in game.MAPW:
			if not game.walkable(x, y):
				continue
			total += 1
			game.from_tile = Vector2i(x, y)
			game.to_tile = Vector2i(x, y)
			game.player.position = Vector2(game.iso_x(x, y), game.iso_y(x, y))
			game._update_occlusion()
			var foot: Vector2 = game.player.position
			# 头肩区：这一块被实心像素压住，人就是"看不见"
			var head := Rect2(foot + Vector2(-14, -74), Vector2(28, 44))
			var best := {}
			for p in game.props:
				if p.player_layer(foot) != -1:
					continue                      # 物件在角色后面，不挡
				var cover := _alpha_cover(p, head)
				if cover <= 0.12:
					continue
				if p.occluded:
					continue                      # 已经渐隐（会挖洞），不算 bug
				if float(best.get("cover", 0.0)) < cover:
					best = { "prop": String(p.data.get("name", "?")), "cover": cover }
			if not best.is_empty():
				bad.append({ "tile": Vector2i(x, y), "prop": best["prop"], "cover": best["cover"] })

	print("[audit] 可走格 ", total, " 个；「头肩被实心像素压住却没渐隐」 ", bad.size(), " 处")
	var by_prop := {}
	for b in bad:
		by_prop[b["prop"]] = int(by_prop.get(b["prop"], 0)) + 1
	for k in by_prop:
		print("  ", k, " ×", by_prop[k])
	for i in mini(bad.size(), 30):
		var b: Dictionary = bad[i]
		print("   格 ", b["tile"], " 被 ", b["prop"], " 压住 头肩实心覆盖 ",
			"%.0f%%" % (float(b["cover"]) * 100.0))
	quit()


## 头肩矩形里，有多少比例被该物件的不透明像素盖住（按贴图 alpha 采样）
func _alpha_cover(p, rect: Rect2) -> float:
	var hit := 0
	var n := 0
	for py in range(int(rect.position.y), int(rect.end.y), 2):
		for px in range(int(rect.position.x), int(rect.end.x), 2):
			n += 1
			var pt := Vector2(px, py)
			for s in p.sprites:
				var img: Image = s.texture.get_image()
				if img == null:
					continue
				var tp: Vector2 = (pt - s.global_position) / s.scale
				if tp.x < 0 or tp.y < 0 or tp.x >= img.get_width() or tp.y >= img.get_height():
					continue
				if img.get_pixel(int(tp.x), int(tp.y)).a > 0.4:
					hit += 1
					break
	return float(hit) / maxf(1.0, float(n))
