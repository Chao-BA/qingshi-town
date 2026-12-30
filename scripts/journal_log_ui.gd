extends CanvasLayer
## 任务日志面板（qingshi/任务日志面板.md）：左下角圆形图标入口 + 四页签半透明面板。
## 快捷键 T；图标常驻 layer 12（同右侧木牌，开其他页被遮罩压暗），面板打开升到 22。
##
## 四页签：系统（全局提示环形50）/日常（当日任务事件，按现实日期分组）/
##         战斗（对战履历环形20，可展开逐手 log）/剧情（对话回放，可展开台词）。
## 数据只读 journal_log.gd，不改任务真值；配色沿用 inventory_ui/quest_ui 深木金边。

signal closed
signal opened

const LOG_SCRIPT := preload("res://scripts/journal_log.gd")
const ICON_PATH := "res://assets/icons/journal_log.png"

const BG := Color("171512", 0.96)
const PANEL := Color("201d18")
const ROW := Color("24211b")
const ROW_ON := Color("3a3327")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const EDGE := Color("4b4438")
const ACTIVE := Color("c8d4a8")

const TABS := ["系统", "日常", "战斗", "剧情"]
const PANEL_W := 540.0
const PANEL_H := 392.0

var log                      # journal_log.gd 实例（由 main 注入）
var _open := false
var _tab := "系统"

var _shade: ColorRect
var _panel: PanelContainer
var _list_box: VBoxContainer
var _tab_btns: Dictionary = {}
var _icon_btn: TextureButton
var _expanded: Dictionary = {}   # 战斗/剧情条目的展开态：key=身份串 → true

var toast_callback: Callable = Callable()


## 图标常驻层：和右侧三个木牌同在 12，打开任意界面(20/28/30)都会被其遮罩压暗。
## 打开本面板时临时升到 22，保证面板浮在最上；关闭后降回 12。
const LAYER_IDLE := 12
const LAYER_OPEN := 22


func _ready() -> void:
	layer = LAYER_IDLE
	if log == null:
		log = LOG_SCRIPT.new()
	if log != null and log.has_signal("changed") and not log.changed.is_connected(refresh):
		log.changed.connect(refresh)
	_build_icon()
	_build_panel()
	_shade.visible = false
	_panel.visible = false


## main 注入数据层。重复调用安全。
func setup(p_log) -> void:
	if log != null and log.has_signal("changed") and log.changed.is_connected(refresh):
		log.changed.disconnect(refresh)
	log = p_log
	if log != null and log.has_signal("changed") and not log.changed.is_connected(refresh):
		log.changed.connect(refresh)
	refresh()


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	layer = LAYER_OPEN   # 面板打开时升层，避免被同层木牌/其他 UI 盖住
	_shade.visible = true
	_panel.visible = true
	_expanded.clear()
	refresh()
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	layer = LAYER_IDLE   # 关面板后降回图标层，重新被其他界面遮罩压暗
	_shade.visible = false
	_panel.visible = false
	closed.emit()


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func set_tab(tab: String) -> void:
	if not TABS.has(tab):
		return
	_tab = tab
	_expanded.clear()
	refresh()


func current_tab() -> String:
	return _tab


# ---------------- 构建 ----------------
func _build_icon() -> void:
	_icon_btn = TextureButton.new()
	_icon_btn.name = "JournalLogIcon"
	if ResourceLoader.exists(ICON_PATH):
		_icon_btn.texture_normal = load(ICON_PATH)
	_icon_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_icon_btn.custom_minimum_size = Vector2(32, 32)
	_icon_btn.anchor_left = 0.0
	_icon_btn.anchor_top = 1.0
	_icon_btn.offset_left = 12
	_icon_btn.offset_top = -44
	_icon_btn.offset_right = 44
	_icon_btn.offset_bottom = -12
	_icon_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_icon_btn.pressed.connect(toggle)
	add_child(_icon_btn)


func _build_panel() -> void:
	# 半透明遮罩：点面板外关闭
	_shade = ColorRect.new()
	_shade.name = "JournalLogShade"
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0.0, 0.0, 0.0, 0.42)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.gui_input.connect(_on_shade_input)
	add_child(_shade)

	_panel = PanelContainer.new()
	_panel.name = "JournalLogPanel"
	_panel.anchor_left = 0.5
	_panel.anchor_top = 0.5
	_panel.offset_left = -PANEL_W / 2.0
	_panel.offset_top = -PANEL_H / 2.0
	_panel.offset_right = PANEL_W / 2.0
	_panel.offset_bottom = PANEL_H / 2.0
	_panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 1, 4))
	add_child(_panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 9)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 9)
	m.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(m)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	m.add_child(col)

	# 顶栏：标题 + 四个页签 + 关闭
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.custom_minimum_size = Vector2(0, 26)
	head.add_child(_label("任务日志", 13, GOLD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	for t in TABS:
		var b := _tab_button(String(t))
		b.pressed.connect(set_tab.bind(String(t)))
		_tab_btns[String(t)] = b
		head.add_child(b)
	var close_btn := Button.new()
	close_btn.name = "JournalLogClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(24, 22)
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(ROW, EDGE, 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(ROW_ON, GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	col.add_child(head)

	col.add_child(_hr())

	var scroll := ScrollContainer.new()
	scroll.name = "JournalLogScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	col.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.name = "JournalLogList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_box)


func _on_shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()


# ---------------- 刷新 ----------------
func refresh() -> void:
	if _list_box == null or log == null:
		return
	for k in _tab_btns:
		var b: Button = _tab_btns[k]
		var on: bool = String(k) == _tab
		b.add_theme_color_override("font_color", GOLD if on else DIM)
		b.add_theme_stylebox_override("normal", _box(ROW_ON if on else ROW, GOLD if on else EDGE, 1, 3))
	_clear_children(_list_box)
	match _tab:
		"系统":
			_build_system()
		"日常":
			_build_daily()
		"战斗":
			_build_battle()
		"剧情":
			_build_story()


func _build_system() -> void:
	var lines: Array = log.system_lines()
	if lines.is_empty():
		_build_empty("还没有系统提示。")
		return
	for e in lines:
		var d := e as Dictionary
		_list_box.add_child(_entry_row(
			"[%s] %s" % [String(d.get("t", "")), String(d.get("text", ""))], "", "", false, "", TEXT))


func _build_daily() -> void:
	var groups: Array = log.daily_by_day()
	if groups.is_empty():
		_build_empty("今天还没有任务记录。")
		return
	for g in groups:
		var gd := g as Dictionary
		var day := String(gd.get("day", ""))
		var head := _label("── %s ──" % day, 10, GOLD)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list_box.add_child(head)
		var items: Array = gd.get("items", [])
		for e in items:
			var d := e as Dictionary
			var kind := String(d.get("kind", ""))
			var dot := "●" if kind == "完成" else "○"
			var colr: Color = ACTIVE if kind == "完成" else TEXT
			var title := "%s %s · %s  %s" % [dot, String(d.get("text", "")), kind, String(d.get("t", ""))]
			_list_box.add_child(_entry_row(title, "", "", false, "", colr))


func _build_battle() -> void:
	var lines: Array = log.battle_lines()
	if lines.is_empty():
		_build_empty("还没有战斗履历。")
		return
	for i in range(lines.size()):
		var d := lines[i] as Dictionary
		var key := "b%d_%s_%s" % [i, String(d.get("t", "")), String(d.get("foe", ""))]
		var expanded: bool = bool(_expanded.get(key, false))
		var res := String(d.get("result", ""))
		var res_cn := _result_label(res)
		var title := "[%s] %s · %s（%s回合）" % [String(d.get("t", "")), res_cn,
			String(d.get("foe", "对手")), str(d.get("rounds", 0))]
		var detail := ""
		if not String(d.get("gain", "")).is_empty():
			detail += "收获：" + String(d.get("gain", "")) + "\n"
		var lg: Array = d.get("log", [])
		if not lg.is_empty():
			detail += "── 逐手 ──\n" + "\n".join(PackedStringArray(lg))
		_list_box.add_child(_entry_row(title, detail, key, expanded, key, _result_color(res)))


func _build_story() -> void:
	var lines: Array = log.story_lines()
	if lines.is_empty():
		_build_empty("还没有对话记录。")
		return
	for i in range(lines.size()):
		var d := lines[i] as Dictionary
		var key := "s%d_%s_%s" % [i, String(d.get("t", "")), String(d.get("who", ""))]
		var expanded: bool = bool(_expanded.get(key, false))
		var who := String(d.get("who", "未知"))
		var title := "[%s] %s" % [String(d.get("t", "")), who]
		var detail := ""
		for ln in (d.get("lines", []) as Array):
			detail += "「%s」\n" % String(ln)
		_list_box.add_child(_entry_row(title, detail, key, expanded, key, TEXT))


# ---------------- 行控件 ----------------
## 一条记录；detail 非空时做成可点击展开（toggle_key 为展开态键，空则不展开）。
func _entry_row(title: String, detail: String, toggle_key: String, expanded: bool,
		key: String, color: Color) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 2)
	var head: Control
	if toggle_key.is_empty() or detail.is_empty():
		var lb := _wrap_label(title, 10, color)
		lb.custom_minimum_size = Vector2(0, 20)
		head = lb
	else:
		var b := Button.new()
		b.text = ("▾ " if expanded else "▸ ") + title
		b.custom_minimum_size = Vector2(0, 24)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 10)
		b.add_theme_stylebox_override("normal", _box(ROW, EDGE, 1, 3))
		b.add_theme_stylebox_override("hover", _box(ROW_ON, GOLD, 1, 3))
		b.add_theme_color_override("font_color", color)
		b.pressed.connect(_on_toggle.bind(key))
		head = b
	wrap.add_child(head)
	if expanded and not detail.is_empty():
		var dlb := _wrap_label(detail.trim_suffix("\n"), 9, DIM)
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_left", 12)
		pad.add_theme_constant_override("margin_top", 2)
		pad.add_theme_constant_override("margin_bottom", 3)
		pad.add_child(dlb)
		wrap.add_child(pad)
	return wrap


func _on_toggle(key: String) -> void:
	_expanded[key] = not bool(_expanded.get(key, false))
	refresh()


func _build_empty(text: String) -> void:
	var lb := _wrap_label(text, 10, DIM)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.custom_minimum_size = Vector2(0, 40)
	_list_box.add_child(lb)


# ---------------- 文案映射 ----------------
func _result_label(res: String) -> String:
	match res:
		"victory":
			return "胜利"
		"defeat":
			return "战败"
		"retreat":
			return "撤退"
	return res if not res.is_empty() else "结束"


func _result_color(res: String) -> Color:
	match res:
		"victory":
			return ACTIVE
		"defeat":
			return Color("d67a6a")
	return GOLD


# ---------------- 小控件 ----------------
func _tab_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(46, 22)
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_stylebox_override("normal", _box(ROW, EDGE, 1, 3))
	b.add_theme_stylebox_override("hover", _box(ROW_ON, Color("9d8a61"), 1, 3))
	b.add_theme_stylebox_override("pressed", _box(ROW_ON, GOLD, 1, 3))
	b.add_theme_color_override("font_color", DIM)
	return b


func _hr() -> ColorRect:
	var r := ColorRect.new()
	r.color = EDGE
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _wrap_label(text: String, size: int, color: Color) -> Label:
	var lb := _label(text, size, color)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lb


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# ---------------- 调试 / 自检 ----------------
func debug_open_tab(tab: String) -> void:
	open()
	set_tab(tab)
