## 一次性工具：把图集里的若干瓦片按 2:1 等距拼成一张预览图（不启动游戏）
## 用法: godot --headless --path . --script tools/preview_atlas.gd -- <atlas.png> <out.png> <宽格数> <高格数> <放大倍数> [索引csv]
##   索引 csv 形如 "0,1,2,3,4,5"，指图集从左到右、从上到下的瓦片序号
extends SceneTree

const TW := 64
const TH := 32
const BG := Color(0.055, 0.06, 0.07, 1.0)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("usage: preview_atlas.gd -- <atlas.png> <out.png> <gw> <gh> [zoom] [idxcsv]")
		quit(1)
		return
	var atlas_path := args[0]
	var out_path := args[1]
	var gw := int(args[2])
	var gh := int(args[3])
	var zoom := 3
	if args.size() > 4:
		zoom = int(args[4])
	var idxs: Array = []
	if args.size() > 5:
		for s in args[5].split(","):
			idxs.append(int(s))
	else:
		idxs = [0, 1, 2, 3, 4, 5]

	var src := Image.new()
	var err := src.load(atlas_path)
	if err != OK:
		print("FAIL load atlas ", atlas_path, " err=", err)
		quit(1)
		return
	src.convert(Image.FORMAT_RGBA8)
	print("atlas ", src.get_width(), "x", src.get_height())
	var cols := src.get_width() / TW

	var cw := (gw + gh) * (TW / 2) + TW
	var ch := (gw + gh) * (TH / 2) + TH
	var dst := Image.create(cw, ch, false, Image.FORMAT_RGBA8)
	dst.fill(BG)

	var ox := gh * (TW / 2)
	for gy in range(gh):
		for gx in range(gw):
			# 用坐标哈希挑变体：可复现，且相邻格不总用同一块
			var h := (gx * 73856093) ^ (gy * 19349663)
			var k: int = int(abs(h) % idxs.size())
			var idx: int = idxs[k]
			var ax := (idx % cols) * TW
			var ay := (idx / cols) * TH
			if ay + TH > src.get_height():
				continue
			var tile := src.get_region(Rect2i(ax, ay, TW, TH))
			var dx := ox + (gx - gy) * (TW / 2)
			var dy := (gx + gy) * (TH / 2)
			dst.blend_rect(tile, Rect2i(0, 0, TW, TH), Vector2i(dx, dy))

	if zoom > 1:
		dst.resize(dst.get_width() * zoom, dst.get_height() * zoom, Image.INTERPOLATE_NEAREST)
	dst.save_png(out_path)
	print("wrote ", out_path, " ", dst.get_width(), "x", dst.get_height())
	quit(0)
