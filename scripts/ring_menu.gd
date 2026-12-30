extends CanvasLayer
const RING_CANVAS_SCRIPT := preload("res://scripts/ring_canvas.gd")
## NPC 环形动作菜单（2026-12-13）：按 F 后 NPC 周围弹一圈圆框按钮，
## 点圆框或按数字键 1..N 直接进对应功能；点「闲聊」才走原来的对话文本。
## 2026-12-23 用户定全局顺序：1 闲聊 / 2 交易 / 3 送礼 / 4 查看 / 5 商店 / 6+ 额外功能
## （由 main._ring_actions_for 按此序组装，缺项顺次前移，数字键连续）。
##
## 世界空间跟随：每帧把宿主 NPC 的世界坐标投影成屏幕坐标（考虑相机平移+缩放），
## 圆框画在那个屏幕位置周围 —— 镜头移动、缩放、切地图时圆框始终贴着 NPC。
## 画布层 layer=29（天色 5 / HUD 10 / 对话 30 之下），圆盘半透明所以看得见 NPC。
##
## 画法沿用 circle_icon.gd 的「暗底 + 细环」，但这里画在屏幕坐标、不缩放：
## 圆盘直径屏幕上恒定 BTN_D，和相机 zoom 无关（数字键提示也恒定大小）。
## 文字用 Label（走项目主题字体 LXGW），不用 draw_string（中文像素字对齐更难控）。

signal chosen(action: String, npc_id: String)   # 选中某动作（action 可为 "":闲聊）
signal cancelled()                              # Esc / 点空白关闭，不结算

## 圆盘几何（逻辑视口 640×400 的像素）
const BTN_D := 44.0            # 圆盘直径
const RING_R := 60.0           # 环半径（NPC 中心到圆盘中心）
const CENTER_LIFT := 34.0      # 环心相对 NPC 脚点抬高多少（约胸口高度）

## 配色：深色半透明底 + 米白环 + 米字，和对话框/关系页同一套深木金
const FILL := Color(0.07, 0.07, 0.05, 0.82)
const RING := Color("b79b62")
const TEXT := Color("f2e6c8")
const NUM := Color("d8bb78")

var _npc: Node2D = null
var _npc_id := ""
var _items: Array = []         # [{label, action}]
var _is_open := false
var _centers: Array = []       # 每个圆盘中心的屏幕坐标 Vector2
var _hit_radius := BTN_D * 0.5
var _hover := -1

var _canvas: Control           # 全屏透明画布，负责 _draw 圆与命中
var _labels: Array = []        # 每项一个 Label（标签文字）
var _num_labels: Array = []    # 每项一个数字角标 Label


func _init() -> void:
	layer = 29
	_canvas = RING_CANVAS_SCRIPT.new()
	_canvas.name = "RingCanvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)


func is_open() -> bool:
	return _is_open


## items: [{label: String, action: String}]，按顺时针从正上方开始摆放
func open(npc: Node2D, npc_id: String, items: Array) -> void:
	if items.is_empty():
		return
	_npc = npc
	_npc_id = npc_id
	_items = items.duplicate(true)
	_is_open = true
	_hover = -1
	_build_labels()
	_reposition()
	_canvas.visible = true
	_canvas.queue_redraw()


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_npc = null
	_npc_id = ""
	_items = []
	_centers = []
	_hover = -1
	_canvas.centers = []
	_canvas.hover = -1
	_canvas.orbit_radius = 0.0
	_canvas.orbit_count = 0
	_canvas.visible = false
	_clear_labels()


func _clear_labels() -> void:
	for lb in _labels:
		_canvas.remove_child(lb)
		lb.queue_free()
	for lb in _num_labels:
		_canvas.remove_child(lb)
		lb.queue_free()
	_labels = []
	_num_labels = []


func _build_labels() -> void:
	_clear_labels()
	for i in _items.size():
		var lb := Label.new()
		lb.text = String((_items[i] as Dictionary).get("label", ""))
		lb.add_theme_font_size_override("font_size", 10)
		lb.add_theme_color_override("font_color", TEXT)
		lb.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		lb.add_theme_constant_override("outline_size", 2)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.size = Vector2(BTN_D, 20.0)
		_canvas.add_child(lb)
		_labels.append(lb)

		var nl := Label.new()
		nl.text = str(i + 1)
		nl.add_theme_font_size_override("font_size", 8)
		nl.add_theme_color_override("font_color", NUM)
		nl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		nl.add_theme_constant_override("outline_size", 2)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nl.size = Vector2(12.0, 12.0)
		_canvas.add_child(nl)
		_num_labels.append(nl)


## 每帧重投影：NPC 走位/相机平滑跟随/缩放时圆框都贴着它
func _process(_delta: float) -> void:
	if not _is_open:
		return
	_reposition()


func _reposition() -> void:
	if not is_instance_valid(_npc) or _items.is_empty():
		_centers = []
		return
	var vp := get_viewport()
	if vp == null:
		return
	var world: Vector2 = _npc.global_position + Vector2(0, -CENTER_LIFT)
	# 世界坐标 → 屏幕（canvas_items 拉伸下，get_canvas_transform 已含相机平移+缩放；
	# 无相机时是单位变换，同样正确）
	var center: Vector2 = vp.get_canvas_transform() * world
	# 2026-12-14：新增「送礼/查看」后最多 5 项，NPC 靠近屏幕上沿时顶上的圆框会被切。
	# 把环心钳在视口内（留出环半径+半个圆框），整圈始终完整可见；鼠标命中用的也是这套坐标。
	var visible := vp.get_visible_rect()
	var margin := RING_R + BTN_D * 0.5 + 2.0
	center.x = clampf(center.x, margin, maxf(margin, visible.size.x - margin))
	center.y = clampf(center.y, margin, maxf(margin, visible.size.y - margin))

	_centers = []
	var n := _items.size()
	for i in n:
		var ang := -PI * 0.5 + TAU * float(i) / float(n)
		var p := center + Vector2(cos(ang), sin(ang)) * RING_R
		_centers.append(p)
		_labels[i].position = p + Vector2(-BTN_D * 0.5, -10.0)
		_num_labels[i].position = p + Vector2(BTN_D * 0.5 - 12.0, -BTN_D * 0.5)
	# 把圆心/悬停/连接环喂给绘制画布，触发重画
	_canvas.centers = _centers
	_canvas.hover = _hover
	_canvas.orbit_center = center
	_canvas.orbit_radius = RING_R
	_canvas.orbit_count = n
	_canvas.queue_redraw()


## 鼠标屏幕坐标命中第几个圆（0 基），没命中返回 -1
func pick_at(screen_pos: Vector2) -> int:
	for i in _centers.size():
		if screen_pos.distance_to(_centers[i]) <= _hit_radius:
			return i
	return -1


func set_hover(idx: int) -> void:
	if idx == _hover:
		return
	_hover = idx
	_canvas.hover = idx
	_canvas.queue_redraw()


func item_count() -> int:
	return _items.size()


func item_action(index: int) -> String:
	if index < 0 or index >= _items.size():
		return ""
	return String((_items[index] as Dictionary).get("action", ""))


func current_actions() -> Array:
	var out: Array = []
	for it in _items:
		out.append(String((it as Dictionary).get("action", "")))
	return out


## 选中并关闭。action 交给 main 结算；npc_id 一起带回，避免结算时找不到人。
func choose(index: int) -> void:
	if not _is_open or index < 0 or index >= _items.size():
		return
	var action := String((_items[index] as Dictionary).get("action", ""))
	var nid := _npc_id
	close()
	chosen.emit(action, nid)
