@tool
extends Node2D
## 房屋尺寸约束图实验场景（2026-12-27）
## 供 AI 出图同时看清：地面占地（6×5）、墙体高度、门洞与门前站位。
## 坐标口径与游戏主程序完全一致：HW=32, HH=16，2:1 等距；
## 墙高 160 逻辑像素：按 house_thatch.png 外墙角柱实测 ≈90px 随 6×5 大屋比例加高；
## 门洞为左前墙 2 格宽 × 96px 高（竖向 1 单位 = 48px，即 2×2 门框，内画田字格线）。
## 用法：Godot 打开 scenes/test/house_constraint_lab.tscn 即可看/改 Inspector 参数；
## 导出 PNG：godot --path . res://scenes/test/house_constraint_lab.tscn -- --shot

const HW := 32.0
const HH := 16.0

@export var 地基沿gx := 6:
	set(v):
		地基沿gx = maxi(1, v)
		queue_redraw()
@export var 地基沿gy := 5:
	set(v):
		地基沿gy = maxi(1, v)
		queue_redraw()
@export var 墙高像素 := 160.0:
	set(v):
		墙高像素 = maxf(8.0, v)
		queue_redraw()
@export var 门洞宽 := 2:
	set(v):
		门洞宽 = clampi(v, 1, 地基沿gx)
		queue_redraw()
@export var 门高像素 := 96.0:
	set(v):
		门高像素 = maxf(8.0, v)
		queue_redraw()
@export var 门洞距东南角 := 3:
	set(v):
		门洞距东南角 = clampi(v, 0, 地基沿gx - 1)
		queue_redraw()

const COL_BG := Color("#1C2026")
const COL_BG_GRID := Color(0.21, 0.24, 0.29, 0.55)
const COL_YELLOW := Color("#FFD54A")
const COL_RED := Color("#FF4D4F")
const COL_GREEN := Color("#3BE27A")
const COL_BLUE := Color("#3DA5FF")
const COL_GRAY_TOP := Color(0.72, 0.76, 0.81, 0.38)
const COL_GRAY_LEFT := Color(0.56, 0.60, 0.66, 0.44)
const COL_GRAY_RIGHT := Color(0.44, 0.48, 0.54, 0.48)
const COL_GRAY_EDGE := Color("#AEB8C4")
const COL_TEXT := Color("#E6EAF0")
const COL_SUB := Color("#A6B0BC")

var _font: Font = null


func _ready() -> void:
	_font = load("res://assets/fonts/LXGWWenKai-Regular.ttf") as Font
	if _font == null:
		_font = ThemeDB.fallback_font
	var args := OS.get_cmdline_user_args()
	if "--shot" in args or "--export-png" in args:
		call_deferred("_capture_png")


func _capture_png() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://render")
	var fname := "house_constraint_6x5.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-name="):
			fname = a.substr("--shot-name=".length())
	var err := img.save_png("res://render/" + fname)
	print("CONSTRAINT PNG err=", err, " path=res://render/", fname, " size=", img.get_width(), "x", img.get_height())
	get_tree().quit()


## 格心 (gx, gy) → 本图逻辑坐标；锚点格 (0,0) 为 6×5 地基最南格，放 origin
func _c(gx: float, gy: float, origin: Vector2) -> Vector2:
	return origin + Vector2((gx - gy) * HW, (gx + gy) * HH)


func _diamond(cx: float, cy: float, origin: Vector2) -> PackedVector2Array:
	var c := _c(cx, cy, origin)
	return PackedVector2Array([
		c + Vector2(0, -HH), c + Vector2(HW, 0),
		c + Vector2(0, HH), c + Vector2(-HW, 0),
	])


func _label(pos: Vector2, text: String, size: int = 12, col: Color = COL_TEXT) -> void:
	if _font != null:
		draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), COL_BG)

	# 淡等距参考底网（每格 64×32，帮助 AI 读出 1 格像素尺度）
	for k in range(-24, 25):
		var x0 := vp.x * 0.5 + k * HW
		draw_line(Vector2(x0 - 360, 0), Vector2(x0 + 360, 720), COL_BG_GRID, 0.6, true)
		draw_line(Vector2(x0 - 360, 720), Vector2(x0 + 360, 0), COL_BG_GRID, 0.6, true)

	var gx_n: int = 地基沿gx
	var gy_n: int = 地基沿gy
	var h: float = 墙高像素
	# 6×5 菱形的包围盒中心相对锚点：x=(-gy_n*HW + gx_n*HW)/2, y=(-(gx_n+gy_n)*HH - h)/2
	var bx := (gx_n - gy_n) * HW * 0.5
	var by := (-(gx_n + gy_n) * HH - h) * 0.5
	# 把包围盒中心放到画面左侧偏中，右侧留图例
	var origin := Vector2(288.0 - bx, 198.0 - by)

	# 6×5 地基四角（外边缘顶点）
	var c_n := _c(-gx_n + 1, -gy_n + 1, origin) + Vector2(0, -HH) # 北
	var c_e := _c(0, -gy_n + 1, origin) + Vector2(HW, 0)          # 东
	var c_s := _c(0, 0, origin) + Vector2(0, HH)                   # 南
	var c_w := _c(-gx_n + 1, 0, origin) + Vector2(-HW, 0)          # 西

	# ---------- 1. 黄色 6×5 地基网格 ----------
	for i in range(gx_n + 1):
		var t := float(i) / float(gx_n)
		draw_line(c_n.lerp(c_e, t), c_w.lerp(c_s, t), COL_YELLOW, 1.0, true)
	for j in range(gy_n + 1):
		var t := float(j) / float(gy_n)
		draw_line(c_n.lerp(c_w, t), c_e.lerp(c_s, t), COL_YELLOW, 1.0, true)

	# ---------- 2. 灰色立方体房屋（墙高参考，半透明以便透出黄网格） ----------
	var up := Vector2(0, -h)
	var t_n := c_n + up
	var t_e := c_e + up
	var t_s := c_s + up
	var t_w := c_w + up
	draw_colored_polygon(PackedVector2Array([t_n, t_e, t_s, t_w]), COL_GRAY_TOP)
	draw_colored_polygon(PackedVector2Array([c_w, c_s, t_s, t_w]), COL_GRAY_LEFT)
	draw_colored_polygon(PackedVector2Array([c_s, c_e, t_e, t_s]), COL_GRAY_RIGHT)
	for pair in [[t_n, t_e], [t_e, t_s], [t_s, t_w], [t_w, t_n],
			[c_w, t_w], [c_s, t_s], [c_e, t_e]]:
		draw_line(pair[0], pair[1], COL_GRAY_EDGE, 1.1, true)

	# ---------- 3. 红色外框：墙脚边界（四角沿轴外扩，dx=2*dy 保证三条边严格平行黄网格） ----------
	var outward := [
		Vector2(0.0, -3.0),  # 北
		Vector2(6.0, 0.0),   # 东
		Vector2(0.0, +3.0),  # 南
		Vector2(-6.0, 0.0),  # 西
	]
	var ring := [c_n + outward[0], c_e + outward[1], c_s + outward[2], c_w + outward[3]]
	for k in range(4):
		draw_line(ring[k], ring[(k + 1) % 4], COL_RED, 2.4, true)

	# ---------- 4. 绿色格子：门口角色站立位置（与门洞同宽，正对蓝框底边） ----------
	var d_end: int = -clampi(门洞距东南角, 0, gx_n - 1)
	var d_start: int = d_end - 门洞宽 + 1
	for gx in range(d_start, d_end + 1):
		var poly := _diamond(float(gx), 1.0, origin)
		draw_colored_polygon(poly, Color(COL_GREEN.r, COL_GREEN.g, COL_GREEN.b, 0.36))
		for k in range(4):
			draw_line(poly[k], poly[(k + 1) % 4], COL_GREEN, 1.5, true)

	# ---------- 5. 蓝色竖框：左前墙 2 格宽 × 2 单位高（竖向 1 单位 = 48px，总高 96px） ----------
	# 左前墙即 W→S 墙脚边（斜率 +0.5）：起点为 (d_start,0) 的西顶点，终点为 (d_end,0) 的南顶点
	var b0 := _c(float(d_start), 0.0, origin) + Vector2(-HW, 0)
	var b1 := _c(float(d_end), 0.0, origin) + Vector2(0, HH)
	var u := Vector2(0, -门高像素)
	var t0 := b0 + u
	var t1 := b1 + u
	draw_colored_polygon(PackedVector2Array([b0, b1, t1, t0]), Color(COL_BLUE.r, COL_BLUE.g, COL_BLUE.b, 0.22))
	for seg in [[b0, b1], [b1, t1], [t1, t0], [t0, b0]]:
		draw_line(seg[0], seg[1], COL_BLUE, 3.0, true)
	# 2×2 田字格线：沿墙竖中线分左右 2 格，水平中线分上下 2 格（每格 48px 高）
	var mid_u := b0.lerp(b1, 0.5)
	draw_line(mid_u, mid_u + u, COL_BLUE, 1.5, true)
	draw_line(b0 + u * 0.5, b1 + u * 0.5, COL_BLUE, 1.5, true)

	# ---------- 6. 尺寸标注与图例 ----------
	# 墙高在南角右侧画竖向标尺，避开红色墙脚框
	var dim_x := c_s.x + 18.0
	draw_line(Vector2(dim_x, c_s.y), Vector2(dim_x, t_s.y), COL_GRAY_EDGE, 1.0, true)
	draw_line(Vector2(dim_x - 4, c_s.y), Vector2(dim_x + 4, c_s.y), COL_GRAY_EDGE, 1.0, true)
	draw_line(Vector2(dim_x - 4, t_s.y), Vector2(dim_x + 4, t_s.y), COL_GRAY_EDGE, 1.0, true)
	# 墙高文字放在左上空白处，引线指向西侧竖棱顶端，避免压在灰盒面上
	draw_line(t_w + Vector2(-4, -2), Vector2(62, 102), COL_GRAY_EDGE, 1.0, true)
	_label(Vector2(20, 68), "墙高 %dpx" % int(h), 12, COL_GRAY_EDGE)
	_label(Vector2(20, 84), "茅草屋比例加高", 10, COL_SUB)

	var mid_ne := c_n.lerp(c_e, 0.5)
	_label(mid_ne + Vector2(6, -18), "%d 格" % gx_n, 12, COL_YELLOW)
	var mid_se := c_e.lerp(c_s, 0.5)
	_label(mid_se + Vector2(12, 8), "%d 格" % gy_n, 12, COL_YELLOW)

	var g_mid := _c(float((d_start + d_end) * 0.5), 1.0, origin)
	draw_line(g_mid + Vector2(-12, 14), g_mid + Vector2(-32, 32), COL_GREEN, 1.0, true)
	_label(Vector2(20, 376), "门口站位 %d 格" % 门洞宽, 11, COL_GREEN)
	draw_line(t0 + Vector2(-6, 0), t0 + Vector2(-42, -18), COL_BLUE, 1.0, true)
	_label(Vector2(24, t0.y - 28), "门洞 %d×2（%dpx 高）" % [门洞宽, int(门高像素)], 11, COL_BLUE)

	var lx := 468.0
	var ly := 26.0
	draw_rect(Rect2(Vector2(lx, ly), Vector2(156, 246)), Color(0.11, 0.13, 0.16, 0.92))
	draw_rect(Rect2(Vector2(lx, ly), Vector2(156, 246)), Color(0.35, 0.40, 0.46, 0.8), 1.0)
	_label(Vector2(lx + 10, ly + 8), "尺寸约束图  6×5", 14, COL_TEXT)
	var rows := [
		[COL_YELLOW, "黄线：%d×%d 地基网格" % [gx_n, gy_n]],
		[COL_RED, "红框：墙脚边界"],
		[COL_GREEN, "绿格：门口角色站位"],
		[COL_BLUE, "蓝框：门洞 %d×2 竖框" % 门洞宽],
		[COL_GRAY_EDGE, "灰盒：墙高 %dpx 参考" % int(h)],
	]
	for k in range(rows.size()):
		var yy := ly + 36 + k * 26
		draw_rect(Rect2(Vector2(lx + 10, yy), Vector2(16, 10)), rows[k][0])
		_label(Vector2(lx + 32, yy - 2), rows[k][1], 11, COL_TEXT)
	_label(Vector2(lx + 10, ly + 176), "1 格 = 64×32 游戏像素", 10, COL_SUB)
	_label(Vector2(lx + 10, ly + 194), "门竖向 1 单位 = 48px", 10, COL_SUB)
	_label(Vector2(lx + 10, ly + 212), "等距 2:1；左前墙开门", 10, COL_SUB)
	_label(Vector2(lx + 10, ly + 228), "房型参考：青石镇茅草屋", 10, COL_SUB)
