## 从 ground_tileset.tres 真正读出瓦片并拼成预览图（验证 tres + 导入后的 ctex 内容是新的）
## 用法: godot --headless --path . --script tools/dump_tileset.gd -- <out.png> <zoom>
extends SceneTree

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var out_path: String = "render/tileset_dump.png"
	var zoom := 3
	if a.size() > 0:
		out_path = a[0]
	if a.size() > 1:
		zoom = int(a[1])
	print("step1 load tres")
	var ts = load("res://assets/ground_tileset.tres")
	if ts == null:
		print("FAIL load tileset")
		quit(1)
		return
	print("step2 get source")
	var src = ts.get_source(0)
	if src == null:
		print("FAIL source")
		quit(1)
		return
	var tex = src.texture
	print("step3 texture=", tex)
	if tex == null:
		print("FAIL texture")
		quit(1)
		return
	var im: Image = tex.get_image()
	print("step4 image=", im)
	if im == null:
		print("FAIL image")
		quit(1)
		return
	im.convert(Image.FORMAT_RGBA8)
	print("atlas ", im.get_width(), "x", im.get_height())
	var cell = src.texture_region_size
	var coords: Array = []
	for i in range(src.get_tiles_count()):
		coords.append(src.get_tile_id(i))
	print("tiles ", coords.size(), " cell ", cell)
	var dst: Image = Image.create(im.get_width(), im.get_height(), false, Image.FORMAT_RGBA8)
	dst.fill(Color(0.09, 0.10, 0.12, 1.0))
	for c in coords:
		var r := Rect2i(int(c.x) * int(cell.x), int(c.y) * int(cell.y), int(cell.x), int(cell.y))
		dst.blit_rect(im, r, r.position)
	print("blitted")
	if zoom > 1:
		dst.resize(dst.get_width() * zoom, dst.get_height() * zoom, Image.INTERPOLATE_NEAREST)
	dst.save_png(out_path)
	print("wrote ", out_path, " ", dst.get_width(), "x", dst.get_height())
	quit(0)
