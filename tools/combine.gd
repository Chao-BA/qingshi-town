## 一次性工具：把 N 张图竖向/横向拼成一张（可选缩放），用于前后对比
## 用法: godot --headless --path . --script tools/combine.gd -- <out.png> <h|v> <scale> <img1> <img2> ...
extends SceneTree


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 4:
		print("usage: combine.gd -- <out.png> <h|v> <scale> <img...>")
		quit(1)
		return
	var out_path := a[0]
	var horiz := a[1] == "h"
	var sc := float(a[2])
	var imgs: Array[Image] = []
	for i in range(3, a.size()):
		var im := Image.new()
		if im.load(a[i]) != OK:
			print("FAIL load ", a[i])
			quit(1)
			return
		im.convert(Image.FORMAT_RGBA8)
		if sc != 1.0:
			im.resize(int(im.get_width() * sc), int(im.get_height() * sc), Image.INTERPOLATE_NEAREST)
		imgs.append(im)

	var gap := 16
	var tw := 0
	var th := 0
	for im in imgs:
		if horiz:
			tw += im.get_width() + gap
			th = max(th, im.get_height())
		else:
			tw = max(tw, im.get_width())
			th += im.get_height() + gap
	if horiz:
		tw -= gap
	else:
		th -= gap

	var dst := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	dst.fill(Color(0.09, 0.10, 0.12, 1.0))
	var ox := 0
	var oy := 0
	for im in imgs:
		dst.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(ox, oy))
		if horiz:
			ox += im.get_width() + gap
		else:
			oy += im.get_height() + gap
	dst.save_png(out_path)
	print("wrote ", out_path, " ", dst.get_width(), "x", dst.get_height())
	quit(0)
