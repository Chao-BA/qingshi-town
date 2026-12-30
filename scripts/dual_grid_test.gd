extends Node2D
## 双网格（dual grid）试验田 —— 等距 64×32 下的 16 块过渡瓦片
##
## 原理（等距专用，与方形网格的"四象限"不同）：
##   一块 64×32 菱形可以裂成 4 块 32×16 的小菱形（上/右/下/左），
##   这 4 块小菱形正好各属于"共用同一个顶点"的 4 个逻辑格。
##   所以渲染瓦片放在「四格交汇的顶点」上，4 位掩码 = 4 个邻居是草还是土。
##   掩码：bit0=上(格 i,j) bit1=右(格 i+1,j) bit2=下(格 i+1,j+1) bit3=左(格 i,j+1)
##   落点公式：渲染层 position = (-HW, 0)，格号与逻辑格同号（整层下移半个瓦片 HH）。
##
## 运行：Godot --path . res://scenes/test/dual_grid_test.tscn -- --dual-shot

const TW := 64
const TH := 32
const HW := 32.0
const HH := 16.0

## 素材取用（图集 512×256，8 列 × 8 行，每格 64×32）
const GRASS_CELL := Vector2i(0, 3)   # 用户自制纯色草地
const DIRT_CELL := Vector2i(0, 1)    # 旧土路（占位，等新素材）

const COLS := 10
const ROWS := 8

var _logic: Array = []   # _logic[j][i] = true → 该格是土
var _layer: TileMapLayer
var _cam: Camera2D
var _zoom := 0.92


func _ready() -> void:
	_build_logic()
	var atlas_img := _build_atlas()
	_save_atlas(atlas_img)
	if OS.get_cmdline_user_args().has("--dg-legend"):
		_build_legend(atlas_img)
	else:
		_build_layer(atlas_img)
		if not OS.get_cmdline_user_args().has("--dg-nogrid"):
			_add_grid_overlay()
	_add_camera()
	_report()
	_capture()


## 16 种组合的对照图：每个掩码单独拉出来放，间距 2 格避免相邻菱形咬合
class LegendFx extends Node2D:
	var marks: Array = []

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		for m in marks:
			var pos: Vector2 = m[0]
			draw_string(font, pos, String(m[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.82))


func _build_legend(atlas_img: Image) -> void:
	var tex := ImageTexture.create_from_image(atlas_img)
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(TW, TH)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(TW, TH)
	for m in 16:
		src.create_tile(Vector2i(m % 4, int(m / 4)))
	ts.add_source(src, 0)
	_layer = TileMapLayer.new()
	_layer.name = "Legend"
	_layer.tile_set = ts
	_layer.position = Vector2(-HW, 0.0)
	_layer.z_index = -20
	add_child(_layer)
	var fx := LegendFx.new()
	fx.z_index = 10
	add_child(fx)
	var bits := ["上", "右", "下", "左"]
	for m in 16:
		var c: int = m % 4
		var r: int = int(m / 4)
		var gx := c * 3
		var gy := r * 3
		_layer.set_cell(Vector2i(gx, gy), 0, Vector2i(c, r))
		var w := Vector2((gx - gy) * HW, (gx + gy) * HH + HH)
		var on := ""
		var off := ""
		for b in 4:
			if (m >> b) & 1:
				on += bits[b]
			else:
				off += bits[b]
		fx.marks.append([w + Vector2(-46, 26), "掩码 %d" % m])


# ---------------------------------------------------------------- 逻辑层
func _build_logic() -> void:
	_logic = []
	for j in ROWS:
		var row := []
		for i in COLS:
			row.append(false)
		_logic.append(row)
	# 一团土（圆）：外缘是凸角、内侧是凹角
	for j in ROWS:
		for i in COLS:
			var d := Vector2(float(i), float(j)) - Vector2(3.4, 2.9)
			if d.length() <= 2.2:
				_logic[j][i] = true
	# 一条直角边（与圆拼出凹角/直边）
	for i in range(6, 10):
		_logic[6][i % COLS] = true
	# 孤立单格（四面全凸角）
	_logic[1][7] = true
	# 斜阶梯（鞍点 / 对角两种情况）
	_logic[4][8] = true
	_logic[3][8] = true
	_logic[2][9] = true


func _grass(i: int, j: int) -> bool:
	if i < 0 or j < 0 or i >= COLS or j >= ROWS:
		return true   # 地图外算草，避免"四周一圈土"的假边界
	return not bool(_logic[j][i])


# ---------------------------------------------------------------- 图集
## 像素 (x,y) 属于哪块小菱形：0=上 1=右 2=下 3=左
func _sub_index(x: int, y: int) -> int:
	var centers := [Vector2(32.0, 8.0), Vector2(48.0, 16.0), Vector2(32.0, 24.0), Vector2(16.0, 16.0)]
	var best := 0
	var best_v := 1.0e9
	for k in 4:
		var c: Vector2 = centers[k]
		var v := absf(float(x) + 0.5 - c.x) / (HW * 0.5) + absf(float(y) + 0.5 - c.y) / (HH * 0.5)
		if v < best_v:
			best_v = v
			best = k
	return best


func _build_atlas() -> Image:
	# --dg-atlas=assets/xxx.png：直接用离线烘好的 16 块图集（256×128）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dg-atlas="):
			var forced := a.substr("--dg-atlas=".length())
			var im := Image.new()
			var e := im.load("res://" + forced)
			if e != OK:
				push_error("载入离线图集失败：%s err=%d" % [forced, e])
			else:
				im.convert(Image.FORMAT_RGBA8)
				print("[双网格] 使用离线图集 %s" % forced)
				return im
	var src_tex: Texture2D = load("res://assets/tiles_ground.png")
	var src_img: Image = src_tex.get_image()
	if src_img.is_compressed():
		src_img.decompress()
	src_img.convert(Image.FORMAT_RGBA8)
	var gimg := src_img.get_region(Rect2i(GRASS_CELL.x * TW, GRASS_CELL.y * TH, TW, TH))
	var dimg: Image
	var cand := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dg-dirt="):
			cand = a.substr("--dg-dirt=".length())
	if cand != "":
		var im := Image.new()
		var e := im.load("res://assets/dirt_cand_%s.png" % cand)
		if e == OK:
			dimg = im
		else:
			push_error("载入候选土失败：assets/dirt_cand_%s.png err=%d" % [cand, e])
			dimg = src_img.get_region(Rect2i(DIRT_CELL.x * TW, DIRT_CELL.y * TH, TW, TH))
	else:
		dimg = src_img.get_region(Rect2i(DIRT_CELL.x * TW, DIRT_CELL.y * TH, TW, TH))
	if dimg.is_compressed():
		dimg.decompress()
	dimg.convert(Image.FORMAT_RGBA8)

	var owner_sub := PackedInt32Array()
	owner_sub.resize(TW * TH)
	for y in TH:
		for x in TW:
			owner_sub[y * TW + x] = _sub_index(x, y)

	# 4×4 张、每张 64×32：掩码 m 放 (m%4, m/4)
	var out := Image.create(TW * 4, TH * 4, false, Image.FORMAT_RGBA8)
	for m in 16:
		var ox: int = (m % 4) * TW
		var oy: int = int(m / 4) * TH
		for y in TH:
			for x in TW:
				var b: int = owner_sub[y * TW + x]
				# 位为 1 取草（同一局部像素），为 0 取土
				if (m >> b) & 1:
					out.set_pixel(ox + x, oy + y, gimg.get_pixel(x, y))
				else:
					out.set_pixel(ox + x, oy + y, dimg.get_pixel(x, y))
	return out


func _save_atlas(img: Image) -> void:
	var big: Image = img.duplicate()
	big.resize(TW * 16, TH * 16, Image.INTERPOLATE_NEAREST)
	var err: int = big.save_png("res://render/dual_16_tiles.png")
	print("[双网格] 16 块图集已存 render/dual_16_tiles.png err=%d" % err)


# ---------------------------------------------------------------- 渲染层
func _build_layer(atlas_img: Image) -> void:
	var tex := ImageTexture.create_from_image(atlas_img)
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(TW, TH)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(TW, TH)
	for m in 16:
		src.create_tile(Vector2i(m % 4, int(m / 4)))
	ts.add_source(src, 0)

	_layer = TileMapLayer.new()
	_layer.name = "DualGrid"
	_layer.tile_set = ts
	## ★等距双网格：格号与逻辑格一致，整层下移半格（+HH）
	_layer.position = Vector2(-HW, 0.0)
	_layer.z_index = -20
	add_child(_layer)

	for j in range(-1, ROWS):
		for i in range(-1, COLS):
			var mask := 0
			if _grass(i, j):
				mask |= 1
			if _grass(i + 1, j):
				mask |= 2
			if _grass(i + 1, j + 1):
				mask |= 4
			if _grass(i, j + 1):
				mask |= 8
			_layer.set_cell(Vector2i(i, j), 0, Vector2i(mask % 4, int(mask / 4)))


# ---------------------------------------------------------------- 叠层 / 相机
class LogicFx extends Node2D:
	var cols := 0
	var rows := 0

	func _draw() -> void:
		var col := Color(1, 1, 1, 0.16)
		for j in rows:
			for i in cols:
				var c := Vector2((i - j) * 32.0, (i + j) * 16.0)
				var p := PackedVector2Array([
					c + Vector2(0, -16), c + Vector2(32, 0), c + Vector2(0, 16),
					c + Vector2(-32, 0), c + Vector2(0, -16),
				])
				draw_polyline(p, col, 1.0)


func _add_grid_overlay() -> void:
	var fx := LogicFx.new()
	fx.name = "LogicGrid"
	fx.cols = COLS
	fx.rows = ROWS
	fx.z_index = 10
	add_child(fx)


func _add_camera() -> void:
	_cam = Camera2D.new()
	var legend := OS.get_cmdline_user_args().has("--dg-legend")
	if legend:
		_cam.position = Vector2(0, 150)
	else:
		_cam.position = Vector2((COLS - ROWS) * HW * 0.5, (COLS + ROWS - 2) * HH * 0.5)
	var z := 0.95 if legend else 0.92
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dg-zoom="):
			z = float(a.substr("--dg-zoom=".length()))
	_zoom = z
	_cam.zoom = Vector2(z, z)
	add_child(_cam)
	_cam.make_current()


# ---------------------------------------------------------------- 自检 / 截图
func _report() -> void:
	var hist := {}
	for j in range(-1, ROWS):
		for i in range(-1, COLS):
			var mask := 0
			if _grass(i, j):
				mask |= 1
			if _grass(i + 1, j):
				mask |= 2
			if _grass(i + 1, j + 1):
				mask |= 4
			if _grass(i, j + 1):
				mask |= 8
			hist[mask] = int(hist.get(mask, 0)) + 1
	var keys := hist.keys()
	keys.sort()
	var s := ""
	for k in keys:
		s += "%d:%d " % [k, hist[k]]
	print("[双网格] 逻辑 %d×%d 共 %d 格；渲染瓦片 %d 块；掩码分布 %s" %
		[COLS, ROWS, COLS * ROWS, (COLS + 1) * (ROWS + 1), s])
	print("[双网格] 渲染层 position=%s（期望 (-32, 0)，比地面层高半个瓦片）" % _layer.position)


func _w2s(w: Vector2) -> Vector2:
	# 窗口可能被拉伸（640×400 逻辑 → 更大的实际渲染尺寸），
	# 所以走 canvas transform + screen transform，而不是手算 zoom。
	var vp := get_viewport()
	var p: Vector2 = vp.get_screen_transform() * (vp.get_canvas_transform() * w)
	return p


## 像素核对：每格取格心 + 四个子菱形各取一点，颜色必须与该格材质一致。
## 只要渲染层偏移错半格，这里必然大面积 bad。
func _verify() -> void:
	var img := get_viewport().get_texture().get_image()
	var bad := 0
	var n := 0
	for j in ROWS:
		for i in COLS:
			var c := Vector2((i - j) * HW, (i + j) * HH)
			var want_dirt := bool(_logic[j][i])
			for off in [Vector2(0, 0), Vector2(0, -8), Vector2(16, 0), Vector2(0, 8), Vector2(-16, 0)]:
				var p := _w2s(c + off)
				var x := int(round(p.x))
				var y := int(round(p.y))
				if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
					continue
				var col := img.get_pixel(x, y)
				n += 1
				if (col.r > col.g) != want_dirt:
					bad += 1
					if bad <= 8:
						print("  bad cell=(%d,%d) off=%s 取到=(%d,%d,%d) 期望=%s" %
							[i, j, str(off), int(col.r * 255), int(col.g * 255), int(col.b * 255),
							"土" if want_dirt else "草"])
	print("[双网格] 像素核对 bad=%d / %d（格心 + 四个子菱形各取一点）" % [bad, n])


func _capture() -> void:
	if not OS.get_cmdline_user_args().has("--dual-shot"):
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	if not OS.get_cmdline_user_args().has("--dg-legend"):
		await _verify()
	var img := get_viewport().get_texture().get_image()
	var fname := "dual_grid_preview.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dg-shot="):
			fname = a.substr("--dg-shot=".length())
	var err: int = img.save_png("res://render/" + fname)
	print("[双网格] 截图 render/%s err=%d" % [fname, err])
	get_tree().quit()
