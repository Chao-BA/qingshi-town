extends SceneTree
## 通用裁剪/放大工具：把任意图片（含 jpg 截图）裁一块放大，方便看清像素对齐。
## 用法：Godot --headless --path . --script res://tools/_cropimg.gd -- --src=<abs or res path> --out=render/x.png --x=0 --y=0 --w=200 --h=200 --scale=3

func _initialize() -> void:
	call_deferred("_run")


func _arg(key: String, dflt: String) -> String:
	var pre := "--" + key + "="
	for a in OS.get_cmdline_user_args():
		if a.begins_with(pre):
			return a.substr(pre.length())
	return dflt


func _run() -> void:
	var src := _arg("src", "")
	var out := _arg("out", "res://render/_crop.png")
	var x := int(_arg("x", "0"))
	var y := int(_arg("y", "0"))
	var w := int(_arg("w", "0"))
	var h := int(_arg("h", "0"))
	var s := int(_arg("scale", "1"))
	var img := Image.load_from_file(src)
	if img == null:
		print("LOAD FAIL ", src)
		quit(1)
		return
	if img.is_compressed():
		img.decompress()
	print("SRC ", img.get_width(), "x", img.get_height(), " fmt=", img.get_format())
	if w <= 0:
		w = img.get_width() - x
	if h <= 0:
		h = img.get_height() - y
	w = mini(w, img.get_width() - x)
	h = mini(h, img.get_height() - y)
	var sub := img.get_region(Rect2i(x, y, w, h))
	if s > 1:
		sub.resize(w * s, h * s, Image.INTERPOLATE_NEAREST)
	DirAccess.make_dir_recursive_absolute("res://render")
	var err := sub.save_png(out)
	print("CROP ", x, ",", y, " ", w, "x", h, " -> ", out, " err=", err)
	quit(0)
