## 把用户给的背景图（含"豆包 AI 生成"水印）处理成角色页模块底图。
##
## 为什么要先处理：水印在右下角，直接铺会把字带进 UI；图是 1344×1792 竖图，
## 模块是横长条，靠 KEEP_ASPECT_COVERED 会裁掉上下 —— 但水印在底部，正好落在裁切区边缘，不保险。
## 所以离线先裁掉底部一条（水印整条在 y≥1747），再缩到一半尺寸，省显存也够清晰。
##
## 跑法：Godot --headless --path . --script res://tools/prep_char_bg.gd
extends SceneTree

const SRC := "res://assets/char_page_bg_src.jpg"
const DST := "res://assets/char_page_bg.png"
## 水印（"豆包 AI 生成"）实测在 y≈1740..1792 之间，裁到 1700 一定干净。
const CROP_BOTTOM := 1700


func _init() -> void:
	var img := Image.new()
	var err := img.load(SRC)
	if err != OK:
		push_error("读不到 %s（err=%d）" % [SRC, err])
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	print("[底图] 原图 %d×%d" % [img.get_width(), img.get_height()])

	var w := img.get_width()
	var h := mini(CROP_BOTTOM, img.get_height())
	var crop := img.get_region(Rect2i(0, 0, w, h))
	# 缩到一半：模块最终显示约 270×276 逻辑像素（2× 屏幕也就 540×552），
	# 一半尺寸 672×850 足够，显存也省三倍。缩小用 LANCZOS，暗部噪点不会糊成块。
	var tw := int(round(w * 0.5))
	var th := int(round(h * 0.5))
	crop.resize(tw, th, Image.INTERPOLATE_LANCZOS)
	var serr := crop.save_png(DST)
	print("[底图] 输出 %d×%d err=%d → %s" % [tw, th, serr, DST])
	quit(0)
