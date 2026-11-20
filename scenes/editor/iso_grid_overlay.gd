@tool
extends Node2D
## 等距网格覆盖层（青石镇搭图编辑器专用）
## 常驻显示菱形格线：不管当前选中 TileMap 还是某个物件，网格都在。
## 额外：选中 Props 下的物件（或它下面的 Sprite/Roof）时，高亮该物件的
## footprint 占格（fw×fh，锚点为最南格），像搭积木时看清它压住哪几格。
## 由 level_editor.gd 自动创建，放在 GroundTiles 之后、Props 之前——
## 格线盖住地表，被物件精灵盖住，不干扰画面。

const HW := 32.0
const HH := 16.0
## 网格覆盖范围随地图实际大小变化（由 level_editor 按搭建外接框设置）
## map_ox/map_oy = 外接框左上格坐标。负坐标地图（在原点左上方也刷过地）必须带原点，
## 否则网格只会从 (0,0) 画起，地图左上一大片没有格线。
var map_ox := 0
var map_oy := 0
var map_w := 24
var map_h := 24

## 选中 GridOverlay 节点可在 Inspector 里随时开关 / 调色。
@export var 显示网格: bool = true:
	set(v):
		显示网格 = v
		queue_redraw()
@export var 线色: Color = Color(1.0, 0.55, 0.25, 0.35):
	set(v):
		线色 = v
		queue_redraw()
@export var 线宽: float = 1.0:
	set(v):
		线宽 = v
		queue_redraw()

## 占格高亮：只读覆盖层，选中检测不写任何节点位置，绝不干扰拖拽/吸附。
@export var 显示占用格: bool = true:
	set(v):
		显示占用格 = v
		queue_redraw()
@export var 占用格填充色: Color = Color(0.20, 0.75, 1.0, 0.30):
	set(v):
		占用格填充色 = v
		queue_redraw()
@export var 占用格线色: Color = Color(0.15, 0.90, 1.0, 0.95):
	set(v):
		占用格线色 = v
		queue_redraw()
@export var 占用格线宽: float = 2.0:
	set(v):
		占用格线宽 = v
		queue_redraw()

var _sel_node: Node2D = null
var _selection_api: Object = null
var _last_anchor: Vector2 = Vector2(1e30, 1e30)


func _ready() -> void:
	# 只在编辑器里轮询选中集合；游戏运行时本层根本不会实例化。
	if Engine.is_editor_hint():
		set_process(true)


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	# 经 Engine.get_singleton 取编辑器接口，避免游戏导出时硬引用 EditorInterface 标识符。
	var ei := Engine.get_singleton("EditorInterface")
	if ei == null:
		return
	_selection_api = ei.call("get_selection")
	if _selection_api == null:
		return
	var nodes: Array = _selection_api.call("get_selected_nodes")
	var found: Node2D = null
	for n in nodes:
		if not (n is Node):
			continue
		var hit := _owner_prop(n)
		if hit != null:
			found = hit
			break
	# 选中物件时刷新一次锚点 meta：脚本热重载/公式升级后，旧场景里可能还是
	# 缺失或过期的值（缺 meta 会算到树冠上方，multi 物件的旧公式会偏一格）。
	# 只在"选中对象变化"时调，避免每帧重复；_ensure_props 幂等且很快。
	if found != null and found != _sel_node:
		var host := get_parent()
		if host != null and host.has_method("_ensure_props"):
			host.call("_ensure_props")
	# 拖动中选中对象不变，但物件锚点在变——位置变了也要重绘，高亮才能实时跟随。

	var anchor := _effective_anchor(found) if found != null else Vector2.ZERO
	if found != _sel_node or anchor.distance_squared_to(_last_anchor) > 0.01:
		_sel_node = found
		_last_anchor = anchor
		queue_redraw()


## 物件有效锚点 = 节点位置 + 精灵位置 + 贴图底尖偏移（即树根/桌腿的真实落点）。
## 这是纯几何量：不管用户之前把精灵拖过多少、吸附有没有把位移转给节点，
## 算出来的落点始终贴着视觉上的物件底部，高亮自然跟着树走。
## tip_offset = (mox,moy)*scale，由 level_editor 建节点/兼容旧节点时写入 meta。
func _effective_anchor(node: Node2D) -> Vector2:
	var sp := node.get_node_or_null("Sprite")
	if sp is Sprite2D:
		var tip: Vector2 = sp.get_meta("tip_offset", Vector2.ZERO)
		return node.position + sp.position + tip
	return node.position


## 选中的是 Sprite/Roof 子节点时，向上找到挂在 Props 下的那个物件节点。
func _owner_prop(node: Node) -> Node2D:
	var parent := get_parent()
	if parent == null:
		return null
	var props := parent.get_node_or_null("Props")
	if props == null:
		return null
	var cur: Node = node
	while cur != null:
		if cur.get_parent() == props:
			return cur as Node2D
		cur = cur.get_parent()
	return null


## 物件当前锚点格 + footprint 覆盖的格子（锚点为最南格，向北/西扩展 fw×fh）。
## ⚠️ 格号必须和导出用同一个函数（level_editor._prop_anchor）：
##    多格物件的落点是「南顶点」= 格心 + HH，直接拿它当格心算会整体偏 (1,1)，
##    青色高亮就比真实占格往南错开一格。single/yOff 的差别同理。
func footprint_cells(node: Node2D) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if node == null:
		return out
	var host := get_parent()
	var cell_v: Vector2i
	if host != null and host.has_method("_prop_anchor"):
		cell_v = host.call("_prop_anchor", node)
	else:
		var p: Vector2 = _effective_anchor(node)
		cell_v = Vector2i(int(round((p.x / HW + p.y / HH) / 2.0)),
			int(round((p.y / HH - p.x / HW) / 2.0)))
	var gx := cell_v.x
	var gy := cell_v.y
	var fw := int(node.get_meta("proto_fw", 1))
	var fh := int(node.get_meta("proto_fh", 1))
	for yy in fh:
		for xx in fw:
			out.append(Vector2i(gx - fw + 1 + xx, gy - fh + 1 + yy))
	return out


func _draw() -> void:
	if 显示网格:
		# 格心 (x,y) = ((x-y)*HW, (x+y)*HH)；菱形四顶点相对格心为
		# 上(0,-HH) 右(+HW,0) 下(0,+HH) 左(-HW,0)。
		# 每格只画「右→下」「下→左」两条边，相邻格自动共享；
		# 循环多带一圈(-1)补出地图左上外边界。
		for y in range(map_oy - 1, map_oy + map_h):
			for x in range(map_ox - 1, map_ox + map_w):
				var cx := (x - y) * HW
				var cy := (x + y) * HH
				var p_right := Vector2(cx + HW, cy)
				var p_bottom := Vector2(cx, cy + HH)
				var p_left := Vector2(cx - HW, cy)
				draw_line(p_right, p_bottom, 线色, 线宽)
				draw_line(p_bottom, p_left, 线色, 线宽)

	if not 显示占用格 or _sel_node == null or not is_instance_valid(_sel_node):
		return
	for cell in footprint_cells(_sel_node):
		var cx := (cell.x - cell.y) * HW
		var cy := (cell.x + cell.y) * HH
		var diamond := PackedVector2Array([
			Vector2(cx, cy - HH), Vector2(cx + HW, cy),
			Vector2(cx, cy + HH), Vector2(cx - HW, cy),
		])
		draw_colored_polygon(diamond, 占用格填充色)
		var loop := diamond.duplicate()
		loop.append(loop[0])
		draw_polyline(loop, 占用格线色, 占用格线宽)
