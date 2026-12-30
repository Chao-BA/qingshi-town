extends CanvasLayer
## 江湖地图 UI（右侧第五枚纯色菱形「地图」入口打开）。
## 2026-12-29 用户定：沧澜州单洲地图，绿=友好 / 蓝=中立 / 红=敌对，共 13 个节点，
##   菱形由代码绘制、可点选；黑风寨与青石镇已接通真实快速传送（10 体力 + 20 文）。
##   底图 assets/parchment_map.png（无文字无标记），淡墨大字「沧澜州」，
##   玩家当前位置用金白罗盘箭头 + 呼吸光环直接叠在所属节点菱形中心（不带文字）。
##   鼠标滚轮以指针为中心缩放（1×~3×）+ 右下角 ＋/－/复位 按钮，放大后可拖拽平移；
##   缩放至 1.45× 及以上逐个浮现参考图样式的红色竖排名牌，缩回 1× 自动隐藏。
##   右上角 28×26 红底「×」退出、底部「启程」古风铜牌、右下角图例开关。
##   全屏面板统一注册 main.register_modal_ui()，四层隔绝自动生效。

signal closed
signal travel_requested(pid: String)

const BG := Color("171512")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const BAR_BG := Color("211d18")
const BAR_EDGE := Color("4b4438")

const MAP_X := 30.0
const MAP_Y := 6.0
const MAP_W := 580.0
const MAP_H := 340.0

const ZOOM_MIN := 1.0
const ZOOM_MAX := 3.0
const NAME_ZOOM := 1.45

const COL_FRIENDLY := Color("56d15a")
const COL_NEUTRAL := Color("4da7ef")
const COL_HOSTILE := Color("e35142")
const COL_DIAMOND_EDGE := Color("3b2b1a")
const PLATE_BG := Color("6c2c25")
const PLATE_EDGE := Color("c49b60")

const FACTION_NAME := {
	"friendly": "友好",
	"neutral": "中立",
	"hostile": "敌对",
}

## 沧澜州 13 个节点：pos 为地图内归一化坐标（0~1），按用户 2026-12-29 名单与阵营。
const PLACES: Array = [
	{"id": "caikuang", "name": "采矿场", "side": "neutral", "pos": [0.20, 0.20]},
	{"id": "liangyi", "name": "两仪门", "side": "neutral", "pos": [0.38, 0.16]},
	{"id": "xiuluo", "name": "修罗宗", "side": "neutral", "pos": [0.56, 0.14]},
	{"id": "huailing", "name": "淮陵城", "side": "friendly", "pos": [0.76, 0.22]},
	{"id": "fulong", "name": "伏龙寺", "side": "neutral", "pos": [0.14, 0.46]},
	{"id": "tingyu", "name": "听雨剑宗", "side": "neutral", "pos": [0.50, 0.36]},
	{"id": "zixiao", "name": "紫霄观", "side": "neutral", "pos": [0.68, 0.36]},
	{"id": "hanshan", "name": "撼山寨", "side": "neutral", "pos": [0.26, 0.68]},
	{"id": "qingshi", "name": "青石镇", "side": "friendly", "pos": [0.42, 0.60]},
	{"id": "huaishui", "name": "淮水漕帮", "side": "neutral", "pos": [0.78, 0.52]},
	{"id": "yehuo", "name": "野火帮", "side": "neutral", "pos": [0.52, 0.84]},
	{"id": "qingnang", "name": "青囊谷", "side": "neutral", "pos": [0.72, 0.72]},
	{"id": "heifeng", "name": "黑风寨", "side": "hostile", "pos": [0.88, 0.84]},
]

var _open := false
var _sel := ""
var _zoom := ZOOM_MIN
var _root: Control
var _viewport: Control
var _content: Control
var _marker_nodes: Dictionary = {}   # id -> Marker
## 2026-12-29 已接通真实传送的两处（先把黑风寨与青石镇打通，其余地点仍为未开放）。
## landing 为布局下标（与 forced_landing / px,py 同口径）。
const TRAVEL_TARGETS := {
	"qingshi": {"map": "v2", "landing": [51, 51]},
	"heifeng": {"map": "bandit_trail", "landing": [7, 15]},
}
const TRAVEL_COST_STAMINA := 10
const TRAVEL_COST_COIN := 20

## 当前游戏地图 → 沧澜州地图节点的归属（室内/附属场景归其所属的州内节点）。
const MAP_TO_PLACE := {
	"v1": "qingshi", "v2": "qingshi",
	"houshan": "qingshi",
	"indoor": "qingshi", "hut": "qingshi", "hut_south": "qingshi",
	"hut_east": "qingshi", "hut_small_south": "qingshi", "hut_small_east": "qingshi",
	"bandit_trail": "heifeng", "bandit_hut": "heifeng", "bandit_hut2": "heifeng",
}

## 由 main 注入，打开地图时读取当前 map_key，保证任何入口都同步玩家位置。
var map_key_provider: Callable = Callable()
var _player_marker: Control
var _player_place := ""

var _dest_lb: Label
var _cost_lb: Label
var _status_lb: Label
var _zoom_lb: Label
var _legend: PanelContainer
var _status_timer: float = 0.0
var _dragging := false
var _drag_from := Vector2.ZERO
var _drag_pos := Vector2.ZERO


func _ready() -> void:
	layer = 20                        # 与行囊/任务/图鉴同层
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func selected_id() -> String:
	return _sel


func zoom() -> float:
	return _zoom


func place_count() -> int:
	return PLACES.size()


func place_side(pid: String) -> String:
	for p in PLACES:
		if String(p["id"]) == pid:
			return String(p["side"])
	return ""


func color_for_side(side: String) -> Color:
	match side:
		"friendly": return COL_FRIENDLY
		"neutral": return COL_NEUTRAL
		"hostile": return COL_HOSTILE
		_: return GOLD


func open() -> void:
	_open = true
	visible = true
	_status_lb.text = ""
	_status_timer = 0.0
	refresh_player()


func place_for_map(mk: String) -> String:
	return String(MAP_TO_PLACE.get(mk, ""))


func player_place() -> String:
	return _player_place


## 打开地图或切图后调用；provider 未注入时保留上次位置，不擅自清掉。
func refresh_player() -> void:
	if map_key_provider.is_valid():
		set_player_place(place_for_map(String(map_key_provider.call())))


func set_player_place(pid: String) -> void:
	_player_place = pid if _marker_nodes.has(pid) else ""
	if _player_marker == null:
		return
	_player_marker.visible = not _player_place.is_empty()
	if _player_place.is_empty():
		return
	var m: Marker = _marker_nodes[_player_place]
	# 直接叠在节点菱形中心（24×24 与 28×28 中心重合），不接收鼠标，不挡点选节点
	_player_marker.position = m.position
	_player_marker.queue_redraw()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


func _process(delta: float) -> void:
	if not _open or _status_timer <= 0.0:
		return
	_status_timer -= delta
	if _status_timer <= 0.0:
		_status_lb.text = ""


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


## 地图上的菱形地点标记：纯色菱形 + 深描边 + 左上高光；
## 缩放达到 NAME_ZOOM 时浮现参考图同款深红竖排名牌，选中/悬停也显示。
class Marker extends Control:
	var pid: String = ""
	var pname: String = ""
	var side: String = "neutral"
	var col: Color = COL_NEUTRAL
	var selected := false
	var hover := false
	var names_visible := false
	var _plate: Panel

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(28, 28)
		var chars: Array = pname.split("")
		var h: int = maxi(28, chars.size() * 13 + 10)
		_plate = Panel.new()
		_plate.name = "NamePlate"
		_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate.position = Vector2(3.0, 7.0 - float(h))
		_plate.size = Vector2(22.0, float(h))
		var sb := StyleBoxFlat.new()
		sb.bg_color = PLATE_BG
		sb.border_color = PLATE_EDGE
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(2)
		sb.content_margin_left = 2.0
		sb.content_margin_right = 2.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		_plate.add_theme_stylebox_override("panel", sb)
		var lb := Label.new()
		lb.text = "\n".join(chars)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 10)
		lb.add_theme_color_override("font_color", Color("f7e8c6"))
		lb.add_theme_constant_override("line_spacing", 0)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lb.set_anchors_preset(Control.PRESET_FULL_RECT)
		_plate.add_child(lb)
		_plate.visible = false
		add_child(_plate)

	func _draw() -> void:
		var c := size / 2.0
		var r := 7.0 if not selected else 8.0
		if selected or hover:
			var oring := PackedVector2Array([
				c + Vector2(0, -r - 4), c + Vector2(r + 4, 0),
				c + Vector2(0, r + 4), c + Vector2(-r - 4, 0),
			])
			oring.append(oring[0])
			draw_polyline(oring, Color("fff2cf") if selected else GOLD, 1.6)
		var pts := PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(r, 0),
			c + Vector2(0, r), c + Vector2(-r, 0),
		])
		draw_colored_polygon(pts, col)
		var loop := pts.duplicate()
		loop.append(loop[0])
		draw_polyline(loop, COL_DIAMOND_EDGE, 1.4)
		var hl := PackedVector2Array([
			c + Vector2(-1.0, -r + 1.5), c + Vector2(-1.0 + r * 0.45, -r + 1.5 + r * 0.45),
			c + Vector2(-1.0, -r + 1.5 + r * 0.9), c + Vector2(-1.0 - r * 0.45, -r + 1.5 + r * 0.45),
		])
		draw_colored_polygon(hl, Color(1, 1, 1, 0.45))

	func refresh_label() -> void:
		if _plate != null:
			_plate.visible = names_visible or selected or hover


## 玩家所在位置：金白罗盘箭头 + 淡金呼吸光环，直接叠在节点菱形中心、不带文字；
## 光环在菱形外缘、箭头略小于菱形，让阵营颜色四角仍可辨识。
class PlayerMarker extends Control:
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(28, 28)

	func _process(delta: float) -> void:
		if not visible:
			return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		var pulse := 0.5 + 0.5 * sin(_t * 2.6)
		draw_arc(c, 12.0 + pulse * 2.0, 0.0, TAU, 28,
			Color(0.96, 0.82, 0.48, 0.18 + 0.22 * pulse), 1.5, true)
		draw_arc(c, 9.5, 0.0, TAU, 24, Color(0.96, 0.82, 0.48, 0.55), 1.0, true)
		var pts := PackedVector2Array([
			c + Vector2(0, -7.5), c + Vector2(5.0, 4.8),
			c + Vector2(0, 2.0), c + Vector2(-5.0, 4.8),
		])
		draw_colored_polygon(pts, Color("f3c96b"))
		var loop := pts.duplicate()
		loop.append(loop[0])
		draw_polyline(loop, Color("fff7e0"), 1.4, true)
		var core := PackedVector2Array([
			c + Vector2(0, -3.5), c + Vector2(1.8, 1.5), c + Vector2(-1.8, 1.5),
		])
		draw_colored_polygon(core, Color("fff7e0"))


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# 首个子节点是 TopBar，符合全库「右上角 28×26 ×」的自检口径。
	var top := HBoxContainer.new()
	top.name = "TopBar"
	top.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top.offset_left = -36.0
	top.offset_right = -4.0
	top.offset_top = 4.0
	top.offset_bottom = 30.0
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.z_index = 10
	_root.add_child(top)

	var close_btn := Button.new()
	close_btn.name = "MapClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("2b1410"), BAR_EDGE, 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("5a2620"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", Color("e05a4a"))
	close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	close_btn.pressed.connect(close)
	top.add_child(close_btn)

	# 实底 #171512（全屏面板统一口径）
	var shade := ColorRect.new()
	shade.name = "SolidBG"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = BG
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)

	# 可缩放地图视口（裁剪越界部分）
	_viewport = Control.new()
	_viewport.name = "MapViewport"
	_viewport.position = Vector2(MAP_X, MAP_Y)
	_viewport.size = Vector2(MAP_W, MAP_H)
	_viewport.clip_contents = true
	_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport.gui_input.connect(_on_viewport_input)
	_root.add_child(_viewport)

	_content = Control.new()
	_content.name = "MapContent"
	_content.position = Vector2.ZERO
	_content.size = Vector2(MAP_W, MAP_H)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.add_child(_content)

	# 羊皮纸山河底图
	var tex: Texture2D = load("res://assets/parchment_map.png")
	var parchment := TextureRect.new()
	parchment.name = "ParchmentMap"
	parchment.texture = tex
	parchment.stretch_mode = TextureRect.STRETCH_SCALE
	parchment.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	parchment.position = Vector2.ZERO
	parchment.size = Vector2(MAP_W, MAP_H)
	parchment.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(parchment)

	# 大号淡墨州名「沧澜州」（照参考图铺在山河之间，不喧宾夺主）
	var title := Label.new()
	title.name = "RegionTitle"
	title.text = "沧澜州"
	title.position = Vector2(MAP_W * 0.5 - 110.0, MAP_H * 0.48 - 34.0)
	title.size = Vector2(220, 74)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 62)
	title.add_theme_color_override("font_color", Color(0.34, 0.26, 0.16, 0.38))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(title)

	# 菱形地点标记
	for p in PLACES:
		var pid := String(p["id"])
		var pos: Array = p["pos"]
		var side := String(p["side"])
		var m := Marker.new()
		m.name = "Marker_" + pid
		m.pid = pid
		m.pname = String(p["name"])
		m.side = side
		m.col = color_for_side(side)
		m.position = Vector2(float(pos[0]) * MAP_W - 14.0, float(pos[1]) * MAP_H - 14.0)
		m.size = Vector2(28, 28)
		m.gui_input.connect(_on_marker_input.bind(pid))
		m.mouse_entered.connect(_on_marker_hover.bind(pid, true))
		m.mouse_exited.connect(_on_marker_hover.bind(pid, false))
		_content.add_child(m)
		_marker_nodes[pid] = m

	# 玩家当前位置标记（叠在最上层）
	_player_marker = PlayerMarker.new()
	_player_marker.name = "PlayerMarker"
	_player_marker.size = Vector2(28, 28)
	_player_marker.z_index = 5
	_player_marker.visible = false
	_content.add_child(_player_marker)

	# 右下角缩放按钮（＋ / － / 复位）与倍率
	var btn_x := MAP_X + MAP_W - 38.0
	var zoom_btns := [
		{"name": "ZoomIn", "text": "＋", "top": MAP_Y + MAP_H - 136.0, "cb": _zoom_in},
		{"name": "ZoomOut", "text": "－", "top": MAP_Y + MAP_H - 106.0, "cb": _zoom_out},
		{"name": "ZoomReset", "text": "1×", "top": MAP_Y + MAP_H - 76.0, "cb": _zoom_reset},
	]
	for zb in zoom_btns:
		var b := Button.new()
		b.name = String(zb["name"])
		b.text = String(zb["text"])
		b.tooltip_text = "放大 / 缩小 / 复位"
		b.custom_minimum_size = Vector2(28, 26)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("normal", _box(Color("2b241b"), GOLD, 1, 4))
		b.add_theme_stylebox_override("hover", _box(Color("4a3f2c"), Color("f4e6bf"), 1, 4))
		b.add_theme_color_override("font_color", GOLD)
		b.position = Vector2(btn_x, float(zb["top"]))
		b.pressed.connect(zb["cb"])
		_root.add_child(b)

	_zoom_lb = Label.new()
	_zoom_lb.name = "ZoomLabel"
	_zoom_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_zoom_lb.add_theme_font_size_override("font_size", 9)
	_zoom_lb.add_theme_color_override("font_color", Color("f2e6c8"))
	_zoom_lb.add_theme_color_override("font_outline_color", Color("17130f"))
	_zoom_lb.add_theme_constant_override("outline_size", 2)
	_zoom_lb.position = Vector2(btn_x - 40.0, MAP_Y + MAP_H - 72.0)
	_zoom_lb.size = Vector2(36, 16)
	_zoom_lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_zoom_lb)

	# 右下角图例开关（同参考图的放大镜位）：点开显示三色说明
	var legend_btn := Button.new()
	legend_btn.name = "LegendToggle"
	legend_btn.text = "＋"
	legend_btn.tooltip_text = "图例"
	legend_btn.custom_minimum_size = Vector2(28, 26)
	legend_btn.focus_mode = Control.FOCUS_NONE
	legend_btn.add_theme_font_size_override("font_size", 13)
	legend_btn.add_theme_stylebox_override("normal", _box(Color("2b241b"), GOLD, 1, 4))
	legend_btn.add_theme_stylebox_override("hover", _box(Color("4a3f2c"), Color("f4e6bf"), 1, 4))
	legend_btn.add_theme_color_override("font_color", GOLD)
	legend_btn.position = Vector2(btn_x, MAP_Y + MAP_H - 46.0)
	legend_btn.pressed.connect(_toggle_legend)
	_root.add_child(legend_btn)

	_legend = PanelContainer.new()
	_legend.name = "Legend"
	_legend.add_theme_stylebox_override("panel", _box(Color("211c16"), GOLD, 1, 3))
	_legend.position = Vector2(MAP_X + MAP_W - 148.0, MAP_Y + 36.0)
	_legend.size = Vector2(138, 94)
	_legend.visible = false
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 3)
	_legend.add_child(lv)
	var ltitle := Label.new()
	ltitle.text = "沧澜州 · 阵营"
	ltitle.add_theme_font_size_override("font_size", 10)
	ltitle.add_theme_color_override("font_color", GOLD)
	lv.add_child(ltitle)
	for side in ["friendly", "neutral", "hostile"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var sw := ColorRect.new()
		sw.color = color_for_side(side)
		sw.custom_minimum_size = Vector2(10, 10)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sw)
		var t := Label.new()
		t.text = String(FACTION_NAME[side])
		t.add_theme_font_size_override("font_size", 9)
		t.add_theme_color_override("font_color", TEXT)
		row.add_child(t)
		lv.add_child(row)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 6)
	var psw := ColorRect.new()
	psw.color = Color("f3c96b")
	psw.custom_minimum_size = Vector2(10, 10)
	psw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prow.add_child(psw)
	var pt := Label.new()
	pt.text = "当前位置"
	pt.add_theme_font_size_override("font_size", 9)
	pt.add_theme_color_override("font_color", TEXT)
	prow.add_child(pt)
	lv.add_child(prow)
	_root.add_child(_legend)

	# 底部深色信息栏：始终 / 目的地 / 启程 / 耗时 / 铜钱
	var bar := ColorRect.new()
	bar.name = "BottomBar"
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.anchor_top = 1.0
	bar.offset_top = -52.0
	bar.offset_left = 0.0
	bar.offset_right = 0.0
	bar.offset_bottom = 0.0
	bar.color = BAR_BG
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bar)

	var btop := ColorRect.new()
	btop.set_anchors_preset(Control.PRESET_TOP_WIDE)
	btop.offset_bottom = 1.0
	btop.color = BAR_EDGE
	btop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(btop)

	var origin := Label.new()
	origin.name = "OriginLabel"
	origin.text = "始终：青石镇"
	origin.position = Vector2(14, 16)
	origin.size = Vector2(112, 22)
	origin.add_theme_font_size_override("font_size", 10)
	origin.add_theme_color_override("font_color", DIM)
	bar.add_child(origin)

	_dest_lb = Label.new()
	_dest_lb.name = "DestLabel"
	_dest_lb.text = "点选地图上的地点"
	_dest_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dest_lb.position = Vector2(126, 16)
	_dest_lb.size = Vector2(190, 22)
	_dest_lb.add_theme_font_size_override("font_size", 10)
	_dest_lb.add_theme_color_override("font_color", GOLD)
	bar.add_child(_dest_lb)

	var go_btn := Button.new()
	go_btn.name = "DepartBtn"
	go_btn.text = "启程"
	go_btn.custom_minimum_size = Vector2(106, 32)
	go_btn.focus_mode = Control.FOCUS_NONE
	go_btn.add_theme_font_size_override("font_size", 13)
	go_btn.add_theme_stylebox_override("normal", _box(Color("594929"), Color("c9ad6a"), 2, 6))
	go_btn.add_theme_stylebox_override("hover", _box(Color("756035"), Color("f4e6bf"), 2, 6))
	go_btn.add_theme_stylebox_override("pressed", _box(Color("44371e"), Color("c9ad6a"), 2, 6))
	go_btn.add_theme_color_override("font_color", Color("f6e8c0"))
	go_btn.position = Vector2(268, 10)
	go_btn.pressed.connect(_on_depart)
	bar.add_child(go_btn)

	_cost_lb = Label.new()
	_cost_lb.name = "CostLabel"
	_cost_lb.text = "耗时：—        0"
	_cost_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cost_lb.position = Vector2(400, 16)
	_cost_lb.size = Vector2(226, 22)
	_cost_lb.add_theme_font_size_override("font_size", 10)
	_cost_lb.add_theme_color_override("font_color", DIM)
	bar.add_child(_cost_lb)

	_status_lb = Label.new()
	_status_lb.name = "MapStatus"
	_status_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lb.set_anchors_preset(Control.PRESET_CENTER)
	_status_lb.position = Vector2(-200, -100)
	_status_lb.size = Vector2(400, 24)
	_status_lb.add_theme_font_size_override("font_size", 11)
	_status_lb.add_theme_color_override("font_color", Color("fff2cf"))
	_status_lb.add_theme_color_override("font_outline_color", Color("17130f"))
	_status_lb.add_theme_constant_override("outline_size", 3)
	_status_lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_status_lb)

	_apply_zoom()


func _clamp_content_pos() -> void:
	if _content == null:
		return
	var min_x := MAP_W - MAP_W * _zoom
	var min_y := MAP_H - MAP_H * _zoom
	_content.position = Vector2(
		clampf(_content.position.x, min_x, 0.0),
		clampf(_content.position.y, min_y, 0.0),
	)


func _apply_zoom() -> void:
	if _content == null:
		return
	_zoom = clampf(_zoom, ZOOM_MIN, ZOOM_MAX)
	_content.scale = Vector2(_zoom, _zoom)
	_clamp_content_pos()
	if _zoom_lb != null:
		_zoom_lb.text = "%.1f×" % _zoom
	var show_names := _zoom >= NAME_ZOOM
	for m in _marker_nodes.values():
		(m as Marker).names_visible = show_names
		(m as Marker).refresh_label()


## 滚轮缩放：anchor 为视口内鼠标位置，不传则视口中心。
func set_zoom(z: float, anchor: Vector2 = Vector2(MAP_W * 0.5, MAP_H * 0.5)) -> void:
	var old_z := _zoom
	var new_z := clampf(z, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(old_z, new_z):
		return
	var w := (anchor - _content.position) / old_z
	_content.position = anchor - w * new_z
	_zoom = new_z
	_apply_zoom()


## 按钮/调试缩放：以选中节点（内容坐标）为焦点，把它放到视口正中。
func zoom_to_focus(z: float) -> void:
	var m: Marker = _marker_nodes.get(_sel)
	var focus := m.position + Vector2(14.0, 14.0) if m != null else Vector2(MAP_W * 0.5, MAP_H * 0.5)
	var new_z := clampf(z, ZOOM_MIN, ZOOM_MAX)
	_content.position = Vector2(MAP_W * 0.5, MAP_H * 0.5) - focus * new_z
	_zoom = new_z
	_apply_zoom()


func zoom_by(step: float, anchor: Vector2) -> void:
	set_zoom(_zoom + step, anchor)


func _zoom_in() -> void:
	zoom_to_focus(_zoom + 0.5)


func _zoom_out() -> void:
	zoom_to_focus(_zoom - 0.5)


func _zoom_reset() -> void:
	_zoom = ZOOM_MIN
	_content.position = Vector2.ZERO
	_apply_zoom()


func _on_viewport_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(0.3, mb.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(-0.3, mb.position)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and _zoom > ZOOM_MIN + 0.01:
			if mb.pressed:
				_dragging = true
				_drag_from = mb.position
				_drag_pos = _content.position
				get_viewport().set_input_as_handled()
			else:
				_dragging = false
			return
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_content.position = _drag_pos + (mm.position - _drag_from)
		_clamp_content_pos()
		get_viewport().set_input_as_handled()


func _on_marker_hover(pid: String, v: bool) -> void:
	var m: Marker = _marker_nodes.get(pid)
	if m == null:
		return
	m.hover = v
	m.refresh_label()
	m.queue_redraw()


func _on_marker_input(event: InputEvent, pid: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var m: Marker = _marker_nodes.get(pid)
	if m == null:
		return
	_sel = pid
	for k in _marker_nodes.keys():
		var other: Marker = _marker_nodes[k]
		other.selected = (String(k) == pid)
		other.refresh_label()
		other.queue_redraw()
	_dest_lb.text = "目的地：%s（%s）" % [m.pname, String(FACTION_NAME[m.side])]
	if TRAVEL_TARGETS.has(pid):
		_cost_lb.text = "耗时：一炷香    %d体力 / %d文" % [TRAVEL_COST_STAMINA, TRAVEL_COST_COIN]
	else:
		_cost_lb.text = "耗时：—        未开放"
	get_viewport().set_input_as_handled()


func _toggle_legend() -> void:
	if _legend != null:
		_legend.visible = not _legend.visible


func _show_status(msg: String) -> void:
	_status_lb.text = msg
	_status_timer = 2.4


func _on_depart() -> void:
	if _sel.is_empty() or not TRAVEL_TARGETS.has(_sel):
		_show_status("该地点尚未开放传送")
		return
	travel_requested.emit(_sel)
