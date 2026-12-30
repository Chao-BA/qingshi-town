extends SceneTree
## 生成按瓦片精确规格的等距工作台贴图（1×2 占地，纯色等距立方体）。
## 瓦片：HW=32 / HH=16，菱形宽64高32，2:1。
## footprint fw=2/fh=1：锚点为南格 (x,y)，另一格 (x-1,y)，两格沿"东-西"轴相邻。
## 等距投影下相邻两格屏幕偏移为 (HW, HH)，不是 (HW, 0)。
## 底面 = 2 格拼成的平行四边形；立方体侧面高 32px（=1 个瓦片菱形高）。
## 三面纯色：顶面浅、左面中、右面深（和现有 workbench 占位图明暗一致）。
##
## 改规格：改 HGT（立方体高）或 c_top/c_left/c_right（配色）后重跑：
##   godot --headless --path . --script tools/gen_workbench_iso.gd
## 生成后若改了尺寸/锚点，同步更新 main.gd PROPS、layout_v2.json、
##   level_editor.gd DEFAULT_PROPS、level_editor_v2.tscn 四处的 mox/moy 与节点参数。

const HW := 32.0
const HH := 16.0
const HGT := 32.0   # 立方体竖直高度

func _initialize() -> void:
	# 等距投影：screen_x=(gx-gy)*HW, screen_y=(gx+gy)*HH；这里 gy=0。
	# 逐格构造立方体：每格顶面菱形 + 朝南的左右两个侧面（高 HGT），两格拼成 1×2 台面。
	var pad := 4.0
	var min_x := -64.0 - pad
	var max_x := 32.0 + pad
	# 两格沿 x 轴相邻时，gx=-1 那格抬高 HW/HH 投影：screen_y=(-1)*HH。
	# 最高点是它的 N 顶点：cy-HH-HGT = -HH-HH-HGT。
	var min_y := -HH * 2.0 - HGT - pad
	var max_y := 16.0 + pad
	var w := int(max_x - min_x)
	var h := int(max_y - min_y)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var c_top := Color(0.78, 0.66, 0.46, 1.0)    # 顶面浅
	var c_left := Color(0.55, 0.42, 0.26, 1.0)   # 左面中
	var c_right := Color(0.42, 0.31, 0.18, 1.0)  # 右面深

	var to_px := func(p: Vector2) -> Vector2i:
		return Vector2i(int(p.x - min_x), int(p.y - min_y))

	for gx in [-1, 0]:
		var cx := float(gx) * HW
		# 关键修复：等距投影里沿 x 轴相邻的两格 y 相差 HH，不能都取 0。
		# 取 0 会让两个顶面菱形重叠，看起来像两个立方体错层/高度不一致。
		var cy := float(gx) * HH
		# 顶面菱形（抬高 HGT）
		var N := Vector2(cx, cy - HH - HGT)
		var E := Vector2(cx + HW, cy - HGT)
		var S := Vector2(cx, cy + HH - HGT)
		var W := Vector2(cx - HW, cy - HGT)
		fill_polygon(img, [W, N, E, S], c_top, to_px)
		# 左侧面（W→S 边向下拉）
		var Wb := Vector2(cx - HW, cy)
		var Sb := Vector2(cx, cy + HH)
		fill_polygon(img, [W, S, Sb, Wb], c_left, to_px)
		# 右侧面（S→E 边向下拉）
		var Eb := Vector2(cx + HW, cy)
		fill_polygon(img, [S, E, Eb, Sb], c_right, to_px)

	var out := "res://assets/workbench.png"
	var err := img.save_png(out)
	if err != OK:
		print("GENWB FAIL save_png err=", err)
		quit(1)
		return
	# 锚点：贴图南顶点（锚点格 S_bot，screen=(0,16)）落在 footprint 南顶点
	var mox := 0.0 - min_x
	var moy := 16.0 - min_y
	print("GENWB OK size=", w, "x", h, " mox=", mox, " moy=", moy, " HGT=", HGT)
	print("GENWB 四处同步 mox/moy=", mox, "/", moy)

func fill_polygon(img: Image, pts: Array, color: Color, to_px: Callable) -> void:
	var px: Array = []
	for p in pts:
		px.append(to_px.call(p))
	var miny := 100000
	var maxy := -100000
	for v in px:
		miny = mini(miny, v.y)
		maxy = maxi(maxy, v.y)
	for y in range(miny, maxy + 1):
		var xs: Array = []
		for i in range(px.size()):
			var a: Vector2i = px[i]
			var b: Vector2i = px[(i + 1) % px.size()]
			if a.y == b.y:
				continue
			if y >= mini(a.y, b.y) and y < maxi(a.y, b.y):
				var t := float(y - a.y) / float(b.y - a.y)
				xs.append(float(a.x) + t * float(b.x - a.x))
		xs.sort()
		var i := 0
		while i + 1 < xs.size():
			var x0 := int(roundf(xs[i]))
			var x1 := int(roundf(xs[i + 1]))
			for x in range(x0, x1):
				if x >= 0 and x < img.get_width() and y >= 0 and y < img.get_height():
					img.set_pixel(x, y, color)
			i += 2
