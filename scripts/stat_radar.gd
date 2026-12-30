extends Control
## 六维雷达图（力量/敏捷/体质/悟性/福缘/定力）。
##
## 只负责：画六边形网格 + 数据多边形 + 六个顶点外侧的加点标签按钮。
## 数据仍由 Attributes 持有；点标签发 add_requested(id)，由 inventory_ui 统一加点和刷新。
## 不声明 class_name（项目约定：新 class_name 要刷全局类缓存，用 preload 注入）。
##
## 布局要点（2026-11-25 修）：
## - 标签位置必须和图形共用同一次几何计算，否则容器 resize 后图形跑到新中心、
##   标签还停在旧坐标 → 整体看着歪。所以用 resized 信号驱动重摆（不是 _resized，
##   Godot 4 的 Control 没有这个虚函数），并在 _draw 里用同一套 _geom()。
## - 标签按"矩形沿该方向的支撑半长"偏移，六个标签边缘到顶点的距离一致，
##   不会出现左右贴进图形、上下离得老远。

signal add_requested(id: String)

const FONT_SCALE := 1.25
func _fs(size) -> int:
	return int(round(float(size) * FONT_SCALE))

const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const GRID := Color("4b4438")
const GRID_SOFT := Color("3a352c")
## 图形显示刻度：属性上限是 20，但开局只有 5、总共 6 点可分配，
## 按 20 画初始图形会缩成一点。按 12 画初始 5 约为 0.42R，加点后变化明显；
## 真超过 12 就钳到最外圈（clamp），只影响图形，数值照实显示。
const GRAPH_MAX := 12.0
const LABEL_W := 70.0
const LABEL_H := 22.0
const LABEL_GAP := 9.0      # 标签边缘与图形顶点之间的空隙
const EDGE_PAD := 4.0       # 标签与控件边缘的最小留白
const MAX_ASPECT := 1.9     # 绘图区最大宽高比：面板全屏后很宽，不收窄会让标签散得太开

var attributes              # 由 inventory_ui 注入
var _ids: Array = []         # 六维顺序（由 inventory_ui 从 Attributes.ORDER 传入）
var _names: Dictionary = {}  # id → 显示名
var rows: Array = []        # 每维：{"id", "value":Label, "add":Button}，给 _attr_rows 复用

var _radius := 40.0
var _center := Vector2.ZERO
var _last_size := Vector2.ZERO
## 2026-12-23：七页整屏放大时，字号/线宽按 ui_scale 放大，标签框几何按 frame_scale 折算，
## 保证标签框视觉尺寸与原布局一致、不会六个叠在一起。
var ui_scale := 1.0
var frame_scale := 1.0

func configure_scale(s: float) -> void:
	ui_scale = clampf(s, 0.8, 2.0)

func configure_frame_scale(s: float) -> void:
	frame_scale = clampf(s, 0.5, 2.0)

func _lw() -> float:
	return LABEL_W * ui_scale * frame_scale

func _lh() -> float:
	return LABEL_H * ui_scale * frame_scale

func _gap() -> float:
	return LABEL_GAP * ui_scale * frame_scale

func _pad() -> float:
	return EDGE_PAD * ui_scale * frame_scale

func setup(attrs, ids: Array, names: Dictionary) -> void:
	attributes = attrs
	_ids = ids.duplicate()
	_names = names.duplicate()
	_build()
	_refresh_values()

## 换查看角色时只换数据源（标签/加号按钮沿用同一批，不重建），再刷数值和重绘。
func set_attributes(attrs) -> void:
	attributes = attrs
	_refresh_values()
	queue_redraw()

## 尺寸变化必须重摆标签：容器把 radar 拉大时图形会跑到新中心，
## 标签若停在旧坐标就整体歪了。用引擎保证的 NOTIFICATION_RESIZED，
## 比连 resized 信号更早、更可靠（信号在布局回调里可能被合并/延后）。
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place_labels()
		queue_redraw()

## 兜底：容器布局在同一帧内多次改 size 时，通知可能被合并，
## 每帧比一次尺寸最保险（Vector2 比较，开销可忽略）。
func _process(_dt: float) -> void:
	if size != _last_size:
		_last_size = size
		_place_labels()
		queue_redraw()

func _build() -> void:
	for c in get_children():
		c.free()
	rows.clear()
	var ids: Array = _ids
	for i in ids.size():
		var id := String(ids[i])
		var btn := Button.new()
		btn.name = "RadarLabel_%s" % id
		btn.custom_minimum_size = Vector2(_lw(), _lh())
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_stylebox_override("normal", _box(Color("1a1814"), GRID, 1, 2))
		btn.add_theme_stylebox_override("hover", _box(Color("2a251d"), GOLD, 1, 2))
		btn.add_theme_stylebox_override("pressed", _box(Color("362f22"), GOLD, 1, 2))
		btn.add_theme_stylebox_override("disabled", _box(Color("161410"), Color("2b2721"), 1, 2))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		# Button 自带内边距，HBox 再缩 5px，文字不贴边框
		h.offset_left = int(round(5 * ui_scale * frame_scale))
		h.offset_top = 0
		h.offset_right = int(round(-5 * ui_scale * frame_scale))
		h.offset_bottom = 0
		btn.add_child(h)

		# 名字吃剩余宽度（左对齐），数值右对齐，"+" 贴右 —— 三者分布均匀，
		# 不会因为名字固定 30 宽而让整行看着偏左。
		var nm := _label(String(_names.get(id, id)), int(round(10 * ui_scale)), TEXT)
		nm.custom_minimum_size = Vector2(24 * ui_scale * frame_scale, 0)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		var val := _label("5", int(round(11 * ui_scale)), GOLD)
		val.custom_minimum_size = Vector2(14 * ui_scale * frame_scale, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(val)
		var plus := _label("+", int(round(11 * ui_scale)), GOLD)
		plus.custom_minimum_size = Vector2(10 * ui_scale * frame_scale, 0)
		plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(plus)

		btn.pressed.connect(_on_label_pressed.bind(id))
		add_child(btn)
		# plus 也存进 rows：点数用完后要把它藏起来（见 _refresh_values），
		# 否则一个点不动的加号还挂在那儿，看着像还能点。
		rows.append({"id": id, "value": val, "add": btn, "plus": plus})
	_place_labels()
	queue_redraw()

func _on_label_pressed(id: String) -> void:
	add_requested.emit(id)

## 六个方向：上→右上→右下→下→左下→左上，对应 力量/敏捷/体质/悟性/福缘/定力
func _angle(i: int) -> float:
	return -PI * 0.5 + TAU * float(i % 6) / 6.0

## 纯计算：绘图区（宽屏收窄并居中）、中心、半径、各方向标签的支撑半长。
## _draw 和 _place_labels 都调它，保证图形与标签永远同源、不会错位。
func _geom() -> Dictionary:
	var w := minf(size.x, size.y * MAX_ASPECT)
	var h := size.y
	var lw := _lw()
	var lh := _lh()
	if w <= 0.0 or h <= 0.0:
		var s0: Array = []
		for i in 6:
			var a0 := _angle(i)
			s0.append(absf(cos(a0)) * lw * 0.5 + absf(sin(a0)) * lh * 0.5)
		return {"center": size * 0.5, "radius": 12.0, "support": s0}
	var c := Vector2((size.x - w) * 0.5 + w * 0.5, h * 0.5)
	var half_w := w * 0.5
	var half_h := h * 0.5

	# 矩形沿某方向的支撑半长：|cos|*W/2 + |sin|*H/2
	var sup: Array = []
	for i in 6:
		var a := _angle(i)
		sup.append(absf(cos(a)) * lw * 0.5 + absf(sin(a)) * lh * 0.5)

	# 半径上限：任一方向的最外标签都要留在绘图区内（留 EDGE_PAD）
	var rmax := minf(half_w, half_h)
	for i in 6:
		var a := _angle(i)
		var ca := absf(cos(a))
		var sa := absf(sin(a))
		var d: float = float(sup[i]) + _gap()
		if ca > 0.001:
			rmax = minf(rmax, (half_w - lw * 0.5 - _pad()) / ca - d)
		if sa > 0.001:
			rmax = minf(rmax, (half_h - lh * 0.5 - _pad()) / sa - d)
	rmax = maxf(rmax, 12.0)
	return {"center": c, "radius": rmax, "support": sup}

func _place_labels() -> void:
	if rows.is_empty():
		return
	var g := _geom()
	_center = g["center"]
	_radius = g["radius"]
	var sup: Array = g["support"]
	for i in rows.size():
		var a := _angle(i)
		var dist: float = _radius + _gap() + float(sup[i % 6])
		var lp: Vector2 = _center + Vector2(cos(a), sin(a)) * dist
		var btn: Button = rows[i]["add"]
		var lw := _lw()
		var lh := _lh()
		btn.custom_minimum_size = Vector2(lw, lh)
		btn.size = Vector2(lw, lh)
		btn.position = (lp - Vector2(lw, lh) * 0.5).round()
	queue_redraw()

func _refresh_values() -> void:
	if attributes == null:
		return
	for e in rows:
		var id := String(e["id"])
		var val: Label = e["value"]
		var btn: Button = e["add"]
		# can_allocate 同时管三件事：点数还有、该维没到上限、id 合法。
		# 三者任一不满足就既禁用按钮、又把"+"藏掉 —— 只把边框调暗（disabled 样式）
		# 是不够的，用户看到"可分配 0 点"旁边还挂着六个加号会以为是没生效。
		var can: bool = attributes.can_allocate(id)
		val.text = str(attributes.value(id))
		btn.disabled = not can
		var plus: Label = e["plus"]
		plus.visible = can
	queue_redraw()

func refresh() -> void:
	# 入树后 size 才被容器算出来；每次刷新都重摆一次标签，避免开局 size=0 时定位错误
	_place_labels()
	_refresh_values()

func _draw() -> void:
	if rows.is_empty():
		return
	# 直接用 _place_labels 算好的几何：图形和标签必须同一套坐标，
	# 否则容器重新布局后图形跑到新中心、标签还在旧位置，整体就歪了。
	var c := _center
	var r := _radius
	if r <= 0.0:
		return
	# 六边形网格：4 圈（3/6/9/12），由内到外淡淡描边
	for ring in 4:
		var rr := r * float(ring + 1) / 4.0
		draw_polyline(_hex_points(c, rr), GRID_SOFT, 1.0 * ui_scale, true)
	# 六条轴线
	for i in 6:
		var a := _angle(i)
		draw_line(c, c + Vector2(cos(a), sin(a)) * r, GRID, 1.0 * ui_scale, true)
	# 数据多边形
	var pts: PackedVector2Array = PackedVector2Array()
	for i in rows.size():
		var id := String(rows[i]["id"])
		var v := 0.0 if attributes == null else float(attributes.value(id))
		var rr := r * clampf(v / GRAPH_MAX, 0.0, 1.0)
		var a := _angle(i)
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, Color(GOLD.r, GOLD.g, GOLD.b, 0.20))
	var loop := PackedVector2Array(pts)
	loop.append(pts[0])
	draw_polyline(loop, GOLD, 2.0 * ui_scale, true)
	for p in pts:
		draw_circle(p, 3.0 * ui_scale, GOLD)

func _hex_points(c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 6:
		var a := _angle(i)
		out.append(c + Vector2(cos(a), sin(a)) * r)
	out.append(out[0])
	return out

func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", _fs(font_size))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.border_width_left = width
	sb.border_width_right = width
	sb.border_width_top = width
	sb.border_width_bottom = width
	return sb
