## 一次性工具：JPEG → PNG（保留原始像素，供 node 后处理管线使用）
## 用法: godot --headless --path . --script tools/jpg2png.gd -- <in.jpg> <out.png>
extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("usage: jpg2png.gd -- <in.jpg> <out.png>")
		quit(1)
		return
	var f := FileAccess.open(args[0], FileAccess.READ)
	if f == null:
		print("FAIL open ", args[0])
		quit(1)
		return
	var buf := f.get_buffer(f.get_length())
	var img := Image.new()
	var err := img.load_jpg_from_buffer(buf)
	print("load err=", err, " size=", img.get_width(), "x", img.get_height())
	if err != OK:
		quit(1)
		return
	err = img.save_png(args[1])
	print("save err=", err, " -> ", args[1])
	quit(0)
