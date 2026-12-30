extends CanvasLayer
## 家园面板（H / 右侧「家园」木牌打开）。一期内容：「回家」按钮 + 仓库与家园概览。
## 存取物品仍走到自家屋 (8,3) 的储物箱前按 F，面板只负责回家/离开与概览。
## 传送口径：在哪张图进入家园，离开时就回到进入前的原地图原坐标。

signal closed
signal go_home
signal leave_home

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

const PANEL_W := 420.0
const PANEL_H := 310.0

var _open := false
var _at_home := false
var _return_desc := ""
var _root: Control
var _main_btn: Button
var _summary_lb: Label
var _return_lb: Label


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func open(at_home: bool, summary: String = "", return_desc: String = "") -> void:
	_at_home = at_home
	_return_desc = return_desc
	_open = true
	visible = true
	if _summary_lb != null:
		_summary_lb.text = summary
	_refresh()


func refresh(summary: String = "", return_desc: String = "") -> void:
	if not summary.is_empty():
		_summary_lb.text = summary
	if not return_desc.is_empty():
		_return_desc = return_desc
	_refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


func _refresh() -> void:
	if _main_btn == null:
		return
	if _at_home:
		_main_btn.text = "离开家园 · 回原地"
		_main_btn.disabled = false
		_return_lb.text = ("离开后回到：%s" % _return_desc) if not _return_desc.is_empty() else "离开后回到进入前的位置"
	else:
		_main_btn.text = "回家"
		_main_btn.disabled = false
		_return_lb.text = "进入自家屋；离开时回到这里"


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.42)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close()
	)
	_root.add_child(dim)

	var box := PanelContainer.new()
	box.name = "HomePanel"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -PANEL_W * 0.5
	box.offset_right = PANEL_W * 0.5
	box.offset_top = -PANEL_H * 0.5
	box.offset_bottom = PANEL_H * 0.5
	box.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	_root.add_child(box)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_bottom", 12)
	box.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)

	var head := HBoxContainer.new()
	var title := _label("家园 · 自家屋", 16, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_btn := Button.new()
	close_btn.name = "HomeClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	v.add_child(head)

	var sub := _label("青石镇的一间小屋，屋里有只储物箱。", 11, DIM)
	v.add_child(sub)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 10)
	cm.add_theme_constant_override("margin_top", 8)
	cm.add_theme_constant_override("margin_right", 10)
	cm.add_theme_constant_override("margin_bottom", 8)
	card.add_child(cm)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	cm.add_child(cv)
	cv.add_child(_label("屋内与仓库", 13, GOLD))
	_summary_lb = _label("", 11, TEXT)
	_summary_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_summary_lb)
	cv.add_child(_label("陈设：储物箱（屋内北墙，按 F 存取）", 11, TEXT))
	cv.add_child(_label("家园布置 / 来客 · 待开放", 10, DIM))
	v.add_child(card)

	_main_btn = Button.new()
	_main_btn.name = "HomeMainButton"
	_main_btn.custom_minimum_size = Vector2(0, 36)
	_main_btn.add_theme_stylebox_override("normal", _box(Color("3a3327"), GOLD, 1, 2))
	_main_btn.add_theme_color_override("font_color", TEXT)
	_main_btn.pressed.connect(_on_main_pressed)
	v.add_child(_main_btn)

	_return_lb = _label("", 10, DIM)
	_return_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_return_lb)


func _on_main_pressed() -> void:
	if _at_home:
		leave_home.emit()
	else:
		go_home.emit()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


static func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


static func _label(txt: String, size: int, col: Color) -> Label:
	var lb := Label.new()
	lb.text = txt
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", col)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb
