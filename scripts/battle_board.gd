extends Control
## 战斗棋盘：只负责画格子/站位/可达高亮和收点击，战斗真值全在 battle_core 的 state 里。
## 图形全部 _draw 画出来，不依赖美术资源；名字和数值由 battle_test.gd 的 Label 显示。
##
## 【2026-12-03 改为等距视角】
## 原来是正交方格；用户要的是《大侠立志传》那种斜 45° 菱形战棋。
## 投影公式（2:1 等距）与场景地图一致：
##   screen.x = ORIGIN.x + (x - y) * HALF_W
##   screen.y = ORIGIN.y + (x + y) * HALF_H
## 逻辑层 battle_core 的 (x,y) 完全不动，只换绘制和点击逆映射。
## 单位按 x+y（屏幕深度）从小到大画，近的压远的，避免站位穿插。

signal cell_clicked(x: int, y: int)

const CORE := preload("res://scripts/battle_core.gd")
const AI := preload("res://scripts/enemy_ai.gd")

const HALF_W := 22.0          # 菱形半宽（整格 44px）
const HALF_H := 11.0          # 菱形半高（整格 22px，2:1 等距）
const ORIGIN := Vector2(172.0, 72.0)   # 格 (0,0) 的中心

var host               # battle_test.gd 实例（动态类型，避免互相 preload 成环）

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## 格坐标 → 屏幕坐标（相对 Control 原点）；自检直接调这个，不靠肉眼。
static func cell_to_screen(x: int, y: int) -> Vector2:
	return ORIGIN + Vector2(float(x - y) * HALF_W, float(x + y) * HALF_H)


## 屏幕坐标 → 格坐标；先反解，再校验落点是否真在菱形内（菱形外不能误命中）。
static func screen_to_cell(p: Vector2) -> Vector2i:
	var dx := p.x - ORIGIN.x
	var dy := p.y - ORIGIN.y
	var a := dx / HALF_W
	var b := dy / HALF_H
	var x := int(round((a + b) * 0.5))
	var y := int(round((b - a) * 0.5))
	if x < 0 or x >= CORE.GRID_W or y < 0 or y >= CORE.GRID_H:
		return Vector2i(-1, -1)
	var c := cell_to_screen(x, y)
	# 菱形判据：|dx|/HALF_W + |dy|/HALF_H <= 1
	if absf(p.x - c.x) / HALF_W + absf(p.y - c.y) / HALF_H > 1.001:
		return Vector2i(-1, -1)
	return Vector2i(x, y)


static func _diamond(c: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(c + Vector2(0, -HALF_H))
	pts.append(c + Vector2(HALF_W, 0))
	pts.append(c + Vector2(0, HALF_H))
	pts.append(c + Vector2(-HALF_W, 0))
	return pts


func _draw() -> void:
	if host == null:
		return
	var st: Dictionary = host.state
	if st.is_empty():
		return
	var hero_id := String(st.get("hero_id", "hero"))
	var dummy_id := String(st.get("dummy_id", "dummy"))
	var my_turn := String(st.get("phase", "ongoing")) == "ongoing" \
		and String(st.get("active", "")) == hero_id
	var reach: Dictionary = {}
	if my_turn and not bool(st.get("moved", false)):
		reach = CORE.reachable(st, hero_id)
	var can_hit := my_turn and CORE.can_attack(st, hero_id, dummy_id)
	var dummy_pos := AI.pos_of(CORE.unit_of(st, dummy_id))

	# 底板：菱形棋盘的四个角（上/右/下/左），比外接矩形更贴画面
	var top := cell_to_screen(0, 0) + Vector2(0, -HALF_H)
	var right := cell_to_screen(CORE.GRID_W - 1, 0) + Vector2(HALF_W, 0)
	var bottom := cell_to_screen(CORE.GRID_W - 1, CORE.GRID_H - 1) + Vector2(0, HALF_H)
	var left := cell_to_screen(0, CORE.GRID_H - 1) + Vector2(-HALF_W, 0)
	var outline := PackedVector2Array([top, right, bottom, left])
	draw_colored_polygon(outline, Color("171411"))
	draw_polyline(outline + PackedVector2Array([top]), Color("6b5a3e"), 1.0)

	# 等距格子：按 x+y 从小到大画（远的先画），棋盘底纹深浅交替
	for sum in range(CORE.GRID_W + CORE.GRID_H - 1):
		for x in range(CORE.GRID_W):
			var y := sum - x
			if y < 0 or y >= CORE.GRID_H:
				continue
			var c := cell_to_screen(x, y)
			var poly := _diamond(c)
			var base := Color("232019") if (x + y) % 2 == 0 else Color("1b1914")
			draw_colored_polygon(poly, base)
			draw_polyline(poly + PackedVector2Array([poly[0]]), Color("3a352b"), 1.0)
			var k := CORE._key(x, y)
			if reach.has(k) and int(reach[k]) > 0:
				draw_colored_polygon(poly, Color("d8bb78", 0.20))
			if can_hit and Vector2i(x, y) == dummy_pos:
				draw_colored_polygon(poly, Color("a4483c", 0.34))

	# 站位的两个单位：按 x+y 排序（屏幕深度），近的压远的
	var alive: Array = []
	for raw in CORE._all_units(st):
		var u: Dictionary = raw
		if bool(u.get("alive", true)):
			alive.append(u)
	alive.sort_custom(func(a, b):
		var pa := AI.pos_of(a)
		var pb := AI.pos_of(b)
		return pa.x + pa.y < pb.x + pb.y)
	for u in alive:
		var p := AI.pos_of(u)
		var c := cell_to_screen(p.x, p.y)
		var is_hero := String(u.get("id", "")) == hero_id
		var body := Color("6f9e9a") if is_hero else Color("9a7750")
		# 小人脚底踩在格心，身子往上立（人物比菱形高，是等距战棋的常态）
		draw_rect(Rect2(c - Vector2(9, 23), Vector2(18, 22)), body)
		draw_rect(Rect2(c - Vector2(9, 23), Vector2(18, 22)), Color("e8ddc2"), false, 1.0)
		if not is_hero:
			draw_line(c + Vector2(-6, -16), c + Vector2(6, -6), Color("5a4430"), 2.0)
			draw_line(c + Vector2(6, -16), c + Vector2(-6, -6), Color("5a4430"), 2.0)
		var hp_max := maxf(1.0, float(u.get("hp_max", 1.0)))
		var ratio := clampf(float(u.get("hp", 0.0)) / hp_max, 0.0, 1.0)
		draw_rect(Rect2(c - Vector2(14, 29), Vector2(28, 3)), Color("2b2420"))
		draw_rect(Rect2(c - Vector2(14, 29), Vector2(28.0 * ratio, 3)),
			Color("9ec98a") if is_hero else Color("c98b6a"))

	# 当前行动者的脚下金框（跟着菱形走）
	var active := String(st.get("active", ""))
	if not active.is_empty():
		for raw in CORE._all_units(st):
			var u: Dictionary = raw
			if String(u.get("id", "")) != active:
				continue
			var p := AI.pos_of(u)
			var poly := _diamond(cell_to_screen(p.x, p.y))
			draw_polyline(poly + PackedVector2Array([poly[0]]), Color("d8bb78"), 2.0)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var e := event as InputEventMouseButton
	if e.button_index != MOUSE_BUTTON_LEFT or not e.pressed:
		return
	var cell := screen_to_cell(e.position)
	if cell.x >= 0:
		cell_clicked.emit(cell.x, cell.y)
