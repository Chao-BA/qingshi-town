extends SceneTree
## 打印精灵底部轮廓（每列最低实心像素 y），供人工分析接地菱形
## 用法：godot --headless --path . --script res://tools/dump_bottom.gd -- <图片> [lum_min]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "res://assets/hall_base_c.png"
	var lum_min: float = float(args[1]) if args.size() > 1 else 0.0
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	print("IMAGE %s  %dx%d  lum_min=%.2f" % [path, w, h, lum_min])
	for mode in ["BOTTOM", "TOP"]:
		print("==== ", mode, " ====")
		var line := ""
		for x in w:
			var by := -1
			if mode == "BOTTOM":
				for y in range(h - 1, -1, -1):
					var px := img.get_pixel(x, y)
					if px.a > 0.05 and (lum_min <= 0.0 or px.get_luminance() >= lum_min):
						by = y
						break
			else:
				for y in h:
					var px := img.get_pixel(x, y)
					if px.a > 0.05 and (lum_min <= 0.0 or px.get_luminance() >= lum_min):
						by = y
						break
			line += "%s:%s " % [x, by]
			if x % 16 == 15:
				print(line)
				line = ""
		if line != "":
			print(line)
	quit(0)
