extends CanvasLayer
## 屏幕右侧的菱形木牌入口：布囊 = 行囊（B），卷轴 = 任务记事（J）。
## 独立于界面本身：界面关着的时候它也得在，玩家才知道"东西从哪儿看"。
##
## 一套画法两处用，靠 title_text / glyph 区分（在 add_child 之前设好）：
##   title_text  牌子下方的字（"物品" / "任务"）
##   glyph       "bag" 布囊 / "scroll" 卷轴

signal pressed

## 牌子整体缩放（2026-12-29 按参考图比例收小）：绘制仍按 DESIGN 坐标系写，
## _draw 里一次缩放带过去，图标 / 菱形边框 / 文字位置一起收小，不用逐个数改。
const SCALE := 0.5
const DESIGN := Vector2(58.0, 88.0)
const SIZE := Vector2(58.0, 88.0) * SCALE
const SHOW_BADGE := false   ## 红色数量角标默认关掉；改回 true 即可恢复

var inventory: Inventory
var title_text := "物品"
var glyph := "bag"
var anchor_top := 112.0         # 距屏幕上边的纵向起点
var anchor_left := -1.0         # >=0 时按左边缘定位（右上角横排用）；否则贴右边缘
var _plate: Plate
var _badge: Control
var _badge_count: Label


## 菱形牌子用 _draw 画：纯色块 + 描边，不引任何新贴图
class Plate extends Control:
	var hover := false
	var glyph := "bag"

	func _draw() -> void:
		# 绘制一律走 DESIGN 坐标系，最后统一缩放；这样菱形、图标、描边一起收小，
		# 不会出现"框缩小了但图标顶出去"的情况。
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(SCALE, SCALE))
		var cx := DESIGN.x * 0.5
		var cy := 29.0
		var r := 27.0
		var pts := PackedVector2Array([
			Vector2(cx, cy - r), Vector2(cx + r, cy),
			Vector2(cx, cy + r), Vector2(cx - r, cy),
		])
		var fill := Color("2c2620") if not hover else Color("44392a")
		var edge := Color("a68c58") if not hover else Color("e6c983")
		draw_colored_polygon(pts, fill)
		var loop := pts.duplicate()
		loop.append(loop[0])
		draw_polyline(loop, edge, 2.0)

		if glyph == "scroll":
			_draw_scroll(cx, cy, edge)
		elif glyph == "book":
			_draw_book(cx, cy, edge)
		elif glyph == "home":
			_draw_home(cx, cy, edge)
		elif glyph == "map":
			_draw_map(cx, cy, edge)
		else:
			_draw_bag(cx, cy, edge)

	## 布囊：上窄下宽的袋身 + 袋口绳结（样图里那个米色的包袱）
	func _draw_bag(cx: float, cy: float, edge: Color) -> void:
		var body := Color("e4d5ac")
		var shade := Color("b9a67d")
		_ellipse(self, Vector2(cx, cy + 4.0), 13.0, 9.0, body)
		_ellipse(self, Vector2(cx, cy + 10.0), 10.0, 4.0, shade)
		# 袋口：一个梯形 + 两根系带
		var neck := PackedVector2Array([
			Vector2(cx - 6, cy - 7), Vector2(cx + 6, cy - 7),
			Vector2(cx + 9, cy - 1), Vector2(cx - 9, cy - 1),
		])
		draw_colored_polygon(neck, body)
		draw_line(Vector2(cx - 9, cy - 7), Vector2(cx - 12, cy - 13), shade, 2.0)
		draw_line(Vector2(cx + 9, cy - 7), Vector2(cx + 12, cy - 13), shade, 2.0)
		_ellipse(self, Vector2(cx, cy - 8), 3.0, 2.0, edge)

	## 卷轴：中间一条米色纸、上下两根深色木轴，纸上三行墨迹（记事本的意思）
	## 尺寸要收在菱形里：菱形在 |dy|=14 处只剩 13px 半宽，所以木轴只敢做到 ±12
	func _draw_scroll(cx: float, cy: float, edge: Color) -> void:
		var paper := Color("e4d5ac")
		var shade := Color("b9a67d")
		var ink := Color("5c5040")
		draw_rect(Rect2(cx - 10.0, cy - 10.0, 20.0, 20.0), paper, true)
		# 纸的左右压线；像素感来自硬边，不描渐变
		draw_line(Vector2(cx - 10.0, cy - 10.0), Vector2(cx - 10.0, cy + 10.0), shade, 1.0)
		draw_line(Vector2(cx + 10.0, cy - 10.0), Vector2(cx + 10.0, cy + 10.0), shade, 1.0)
		# 三行字
		for i in 3:
			var y := cy - 5.0 + float(i) * 5.0
			var w := 12.0 if i < 2 else 8.0
			draw_line(Vector2(cx - 6.0, y), Vector2(cx - 6.0 + w, y), ink, 2.0)
		# 上下两根木轴
		draw_rect(Rect2(cx - 12.0, cy - 14.0, 24.0, 4.0), shade, true)
		draw_rect(Rect2(cx - 12.0, cy + 10.0, 24.0, 4.0), shade, true)
		draw_line(Vector2(cx - 12.0, cy - 14.0), Vector2(cx + 12.0, cy - 14.0), edge, 1.0)
		draw_line(Vector2(cx - 12.0, cy + 14.0), Vector2(cx + 12.0, cy + 14.0), edge, 1.0)

	## 书册：摊开的两页米色纸 + 中间深色书脊，几道墨线表示"录在那里"。
	## 同样收在菱形内（±12 宽、±13 高）。
	func _draw_book(cx: float, cy: float, edge: Color) -> void:
		var paper := Color("e4d5ac")
		var shade := Color("b9a67d")
		var ink := Color("5c5040")
		var left := PackedVector2Array([
			Vector2(cx, cy - 11), Vector2(cx - 11, cy - 12),
			Vector2(cx - 11, cy + 11), Vector2(cx, cy + 12),
		])
		var right := PackedVector2Array([
			Vector2(cx, cy - 11), Vector2(cx + 11, cy - 12),
			Vector2(cx + 11, cy + 11), Vector2(cx, cy + 12),
		])
		draw_colored_polygon(left, paper)
		draw_colored_polygon(right, paper)
		draw_polyline(left, shade, 1.0)
		draw_polyline(right, shade, 1.0)
		draw_line(Vector2(cx, cy - 11), Vector2(cx, cy + 12), shade, 2.0)
		for sgn in [-1.0, 1.0]:
			for i in 3:
				var y := cy - 6.0 + float(i) * 5.0
				draw_line(Vector2(cx + sgn * 2.0, y), Vector2(cx + sgn * 8.0, y), ink, 1.0)
		draw_line(Vector2(cx - 11, cy - 12), Vector2(cx, cy - 11), edge, 1.0)
		draw_line(Vector2(cx, cy - 11), Vector2(cx + 11, cy - 12), edge, 1.0)

	## 折页地图：三折米色羊皮纸 + 墨色路线与叉号（地图入口，纯色块、收在菱形 ±13 内）
	func _draw_map(cx: float, cy: float, edge: Color) -> void:
		var paper := Color("e4d5ac")
		var shade := Color("b9a67d")
		var ink := Color("5c5040")
		var left := PackedVector2Array([
			Vector2(cx - 13, cy - 9), Vector2(cx - 5, cy - 11),
			Vector2(cx - 5, cy + 11), Vector2(cx - 13, cy + 9),
		])
		var mid := PackedVector2Array([
			Vector2(cx - 5, cy - 11), Vector2(cx + 5, cy - 9),
			Vector2(cx + 5, cy + 11), Vector2(cx - 5, cy + 11),
		])
		var right := PackedVector2Array([
			Vector2(cx + 5, cy - 9), Vector2(cx + 13, cy - 11),
			Vector2(cx + 13, cy + 9), Vector2(cx + 5, cy + 11),
		])
		draw_colored_polygon(left, shade)
		draw_colored_polygon(mid, paper)
		draw_colored_polygon(right, shade)
		draw_polyline(left, edge, 1.0)
		draw_polyline(mid, edge, 1.0)
		draw_polyline(right, edge, 1.0)
		# 折痕
		draw_line(Vector2(cx - 5, cy - 11), Vector2(cx - 5, cy + 11), ink, 1.0)
		draw_line(Vector2(cx + 5, cy - 9), Vector2(cx + 5, cy + 11), ink, 1.0)
		# 墨色虚线路线 + 目的地叉号
		for i in 3:
			var x0 := cx - 9.0 + float(i) * 6.0
			draw_line(Vector2(x0, cy - 2.0 + (1.0 if i % 2 == 1 else -1.0)),
					Vector2(x0 + 3.0, cy - 1.0 + (1.0 if i % 2 == 1 else -1.0)), ink, 1.4)
		draw_line(Vector2(cx + 7, cy - 5), Vector2(cx + 11, cy - 1), ink, 1.6)
		draw_line(Vector2(cx + 11, cy - 5), Vector2(cx + 7, cy - 1), ink, 1.6)

	## 小屋：尖屋顶 + 米色墙身 + 深色门（家园入口，同样收在菱形 ±13 内）
	func _draw_home(cx: float, cy: float, edge: Color) -> void:
		var wall := Color("e4d5ac")
		var shade := Color("b9a67d")
		var door := Color("5c5040")
		var roof := PackedVector2Array([
			Vector2(cx, cy - 13), Vector2(cx - 13, cy - 1), Vector2(cx + 13, cy - 1),
		])
		draw_colored_polygon(roof, shade)
		draw_polyline(roof, edge, 1.0)
		draw_rect(Rect2(cx - 10, cy - 1, 20, 13), wall, true)
		draw_line(Vector2(cx - 10, cy - 1), Vector2(cx - 10, cy + 12), shade, 1.0)
		draw_line(Vector2(cx + 10, cy - 1), Vector2(cx + 10, cy + 12), shade, 1.0)
		draw_rect(Rect2(cx - 3, cy + 4, 6, 8), door, true)

	static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in 16:
			var a := TAU * float(i) / 16.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		ci.draw_colored_polygon(pts, col)


func _ready() -> void:
	layer = 12                      # HUD(10) 之上、行囊(20) / 对话(30) 之下
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_plate = Plate.new()
	_plate.name = "BagButton"
	_plate.glyph = glyph
	_plate.custom_minimum_size = SIZE
	_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	if anchor_left >= 0.0:
		_plate.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_plate.offset_left = anchor_left
		_plate.offset_right = anchor_left + SIZE.x
	else:
		_plate.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_plate.offset_right = -8.0
		_plate.offset_left = -8.0 - SIZE.x
	_plate.offset_top = anchor_top
	_plate.offset_bottom = anchor_top + SIZE.y
	_plate.gui_input.connect(_on_input)
	_plate.mouse_entered.connect(_on_hover.bind(true))
	_plate.mouse_exited.connect(_on_hover.bind(false))
	root.add_child(_plate)

	_badge = ColorRect.new()
	_badge.name = "Badge"
	_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_badge.offset_right = -3.0 * SCALE
	_badge.offset_left = -18.0 * SCALE
	_badge.offset_top = 3.0 * SCALE
	_badge.offset_bottom = 18.0 * SCALE
	_badge.color = Color("d34b3c")
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(_badge)

	_badge_count = Label.new()
	_badge_count.set_anchors_preset(Control.PRESET_FULL_RECT)
	_badge_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_count.add_theme_font_size_override("font_size", 8)
	_badge_count.add_theme_color_override("font_color", Color("fff4e0"))
	_badge_count.add_theme_color_override("font_outline_color", Color("5c1d16"))
	_badge_count.add_theme_constant_override("outline_size", 2)
	_badge_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_child(_badge_count)

	var lb := Label.new()
	lb.text = title_text
	lb.set_anchors_preset(Control.PRESET_FULL_RECT)
	lb.offset_top = 58.0 * SCALE
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.add_theme_font_size_override("font_size", 8)
	lb.add_theme_color_override("font_color", Color("f4e6bf"))
	lb.add_theme_color_override("font_outline_color", Color("171310"))
	lb.add_theme_constant_override("outline_size", 3)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(lb)

	if inventory != null and not inventory.changed.is_connected(_refresh_badge):
		inventory.changed.connect(_refresh_badge)
	_refresh_badge()


func _refresh_badge() -> void:
	var n := 0 if inventory == null else inventory.used_slots()
	_badge_count.text = str(n)
	_badge.visible = SHOW_BADGE and n > 0


func _on_hover(v: bool) -> void:
	_plate.hover = v
	_plate.queue_redraw()


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		get_viewport().set_input_as_handled()
