extends SceneTree
## 一次性小工具：量行走图某一帧里"不透明像素"的包围盒，顺便看看每行朝向。
## 用法：godot --headless --path . --script res://tools/_bbox.gd

func _init() -> void:
	var img := Image.load_from_file("res://assets/player_wuxia05.png")
	if img == null:
		print("BBOX 读不到图")
		quit()
		return
	print("BBOX sheet=", img.get_width(), "x", img.get_height())
	var f := 64
	for row in range(img.get_height() / f):
		var minx := 999
		var miny := 999
		var maxx := -1
		var maxy := -1
		for y in range(row * f, row * f + f):
			for x in range(0, f):
				if img.get_pixel(x, y).a > 0.05:
					minx = mini(minx, x)
					maxx = maxi(maxx, x)
					miny = mini(miny, y - row * f)
					maxy = maxi(maxy, y - row * f)
		if maxx < 0:
			print("BBOX row=", row, " 全透明")
		else:
			print("BBOX row=", row, " x=", minx, "..", maxx, " y=", miny, "..", maxy,
				" size=", maxx - minx + 1, "x", maxy - miny + 1)
	quit()
