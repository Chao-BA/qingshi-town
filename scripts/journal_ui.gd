extends Control
## 江湖事页（行囊「记事」页签）：来源 `记事页面设计.md` 草案 v1。
##
## 本期只做江湖事本体：任务 / 见闻 / 线索，按地点分组，左列表右详情，追踪上限 3 条。
## 江湖手札是独立书本页，这里只留右上角入口按钮，不做翻页/分卷/目录。
## 数据由 main 注入 journal.gd；任务状态/进度由 journal 的 provider 现算，UI 不另立真值。
## 配色沿用 inventory_ui / relation_ui 的深木 + 金边 + 米字。

const JOURNAL_SCRIPT := preload("res://scripts/journal.gd")

const FONT_SCALE := 1.25
func _fs(size) -> int:
	return int(round(float(size) * FONT_SCALE))

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const PANEL := Color("24211b")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const EDGE := Color("4b4438")
const ACTIVE := Color("c8d4a8")
const FAILED := Color("d67a6a")
const CLUE := Color("9dc9d8")

signal handbook_requested

var journal
var toast_callback: Callable = Callable()
var open_relation_callback: Callable = Callable()
var name_provider: Callable = Callable()

var _category := JOURNAL_SCRIPT.CAT_TASK
var _place := "青石镇"
var _selected := ""

var _count_label: Label
var _left_box: VBoxContainer
var _list_box: VBoxContainer
var _detail_box: VBoxContainer
var _cat_buttons: Array = []
var _place_buttons: Array = []
var _list_rows: Array = []


func _ready() -> void:
	if journal == null:
		journal = JOURNAL_SCRIPT.new()
	_build_ui()
	refresh()


## 由 inventory_ui 在挂页后注入。重复调用安全。
func setup(p_journal, p_toast: Callable, p_open_relation: Callable, p_name_provider: Callable) -> void:
	if journal != null and journal.has_signal("changed") and journal.changed.is_connected(refresh):
		journal.changed.disconnect(refresh)
	journal = p_journal
	toast_callback = p_toast
	open_relation_callback = p_open_relation
	name_provider = p_name_provider
	if journal != null and journal.has_signal("changed") and not journal.changed.is_connected(refresh):
		journal.changed.connect(refresh)
	refresh()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 5)
	add_child(page)

	# 顶栏：标题 + 进行中/全部 + 分类 tab + 手札入口（入口按钮本期只提示，书页另做）
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.custom_minimum_size = Vector2(0, 26)
	head.add_child(_label("江湖事", 13, GOLD))
	_count_label = _label("进行中 0 / 全部 0", 10, DIM)
	head.add_child(_count_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	for cat in JOURNAL_SCRIPT.CATEGORIES:
		var cb := _tab_button(String(cat), _on_category.bind(String(cat)))
		_cat_buttons.append({"id": String(cat), "button": cb})
		head.add_child(cb)
	head.add_child(_tab_button("手札 ▸", _on_handbook))
	page.add_child(head)

	page.add_child(_hr())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	page.add_child(body)

	# 左栏：沧淮州 › 淮陵城 / 青石镇 / 全州，下面是当前分组的条目。
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(176, 0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 1, 3))
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 5)
	lm.add_theme_constant_override("margin_right", 5)
	lm.add_theme_constant_override("margin_top", 5)
	lm.add_theme_constant_override("margin_bottom", 5)
	left_panel.add_child(lm)
	var ls := ScrollContainer.new()
	ls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hide_scrollbar(ls)
	lm.add_child(ls)
	_left_box = VBoxContainer.new()
	_left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_box.add_theme_constant_override("separation", 3)
	ls.add_child(_left_box)
	body.add_child(left_panel)

	_left_box.add_child(_label("沧淮州", 12, GOLD))
	for place in JOURNAL_SCRIPT.PLACES:
		var pb := _place_button(String(place))
		pb.pressed.connect(_on_place.bind(String(place)))
		_place_buttons.append({"id": String(place), "button": pb})
		_left_box.add_child(pb)
	_left_box.add_child(_hr())
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 3)
	_left_box.add_child(_list_box)

	# 右栏：条目详情
	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size = Vector2(220, 0)
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 1, 3))
	var dm := MarginContainer.new()
	dm.add_theme_constant_override("margin_left", 7)
	dm.add_theme_constant_override("margin_right", 7)
	dm.add_theme_constant_override("margin_top", 6)
	dm.add_theme_constant_override("margin_bottom", 6)
	detail_panel.add_child(dm)
	var ds := ScrollContainer.new()
	ds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ds.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hide_scrollbar(ds)
	dm.add_child(ds)
	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 4)
	ds.add_child(_detail_box)
	body.add_child(detail_panel)


# ---------------- 刷新 ----------------
func refresh() -> void:
	if journal == null or _detail_box == null or _list_box == null:
		return
	_count_label.text = "进行中 %d / 全部 %d" % [journal.active_count(), journal.visible_count()]
	_refresh_cat_buttons()
	_refresh_place_buttons()
	_build_list()
	_build_detail()


func _refresh_cat_buttons() -> void:
	for e in _cat_buttons:
		var b: Button = e["button"]
		var on: bool = String(e["id"]) == _category
		b.add_theme_color_override("font_color", GOLD if on else DIM)
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
			GOLD if on else EDGE, 1, 3))


func _refresh_place_buttons() -> void:
	for e in _place_buttons:
		var place := String(e["id"])
		var b: Button = e["button"]
		var on: bool = place == _place
		b.text = "%s (%d)" % [place, journal.visible_count(_category, place)]
		b.add_theme_color_override("font_color", GOLD if on else TEXT)
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
			GOLD if on else EDGE, 1, 3))


func _build_list() -> void:
	_clear_children(_list_box)
	_list_rows.clear()
	var ids: Array = journal.visible_entries(_category, _place)
	if ids.is_empty():
		_selected = ""
		var hint := _wrap_label("这一处还没有记下的%s。" % _category, 10, DIM)
		_list_box.add_child(hint)
		return
	if not ids.has(_selected):
		_selected = String(ids[0])

	for id_v in ids:
		var id := String(id_v)
		var on: bool = id == _selected
		var row := Button.new()
		row.name = "JournalRow_%s" % id
		row.custom_minimum_size = Vector2(0, 40)
		row.add_theme_stylebox_override("normal", _box(PANEL if not on else Color("3a3327"),
			EDGE if not on else GOLD, 1, 3))
		row.add_theme_stylebox_override("hover", _box(Color("4a4030"), Color("9d8a61"), 1, 3))
		row.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))

		# Button 不是 Container：内嵌 VBox 必须先铺满按钮再留边距，否则文字会顶出框外。
		var mb := MarginContainer.new()
		mb.set_anchors_preset(Control.PRESET_FULL_RECT)
		mb.add_theme_constant_override("margin_left", 7)
		mb.add_theme_constant_override("margin_right", 5)
		mb.add_theme_constant_override("margin_top", 4)
		mb.add_theme_constant_override("margin_bottom", 3)
		mb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 1)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title := _label("%s %s" % [journal.status_dot_of(id), journal.title_of(id)],
			11, GOLD if on else TEXT)
		var status: String = String(journal.status_label_of(id))
		var prog: String = String(journal.progress_text_of(id))
		var sub_text: String = status if prog.is_empty() else "%s · %s" % [status, prog]
		var sub := _label(sub_text, 9, _status_color(journal.status_of(id)))
		vb.add_child(title)
		vb.add_child(sub)
		mb.add_child(vb)
		row.add_child(mb)
		row.pressed.connect(_on_entry_selected.bind(id))
		_list_box.add_child(row)
		_list_rows.append({"id": id, "row": row, "title": title, "status": sub})


func _build_detail() -> void:
	_clear_children(_detail_box)
	if _selected.is_empty() or not journal.is_visible(_selected):
		var hint := _wrap_label("从左边挑一条记事。\n追踪最多 3 条，会显示在屏幕角落。", 10, DIM)
		_detail_box.add_child(hint)
		return
	var id := _selected
	var kind: String = String(journal.type_of(id))
	var title: String = "【%s】%s" % [kind, journal.title_of(id)] if not kind.is_empty() else String(journal.title_of(id))
	var status_text: String = "%s %s" % [String(journal.status_dot_of(id)), String(journal.status_label_of(id))]
	var prog: String = String(journal.progress_text_of(id))
	if not prog.is_empty():
		status_text += " · " + prog

	_detail_box.add_child(_wrap_label(title, 13, GOLD))
	_detail_box.add_child(_label(status_text, 10, _status_color(journal.status_of(id))))
	_detail_box.add_child(_hr())

	var goal: String = String(journal.goal_of(id))
	if not goal.is_empty():
		_detail_box.add_child(_wrap_label("目标：" + goal, 10, TEXT))
	var desc: String = String(journal.desc_of(id))
	if not desc.is_empty():
		_detail_box.add_child(_wrap_label(desc, 10, DIM))
	var reward: String = String(journal.reward_of(id))
	if not reward.is_empty():
		_detail_box.add_child(_wrap_label("奖励：" + reward, 10, ACTIVE))
	_detail_box.add_child(_hr())

	# 关联人物：点击打开关系页对应人物（未结识由 main 给提示）。
	var related: Array = journal.related_of(id)
	if not related.is_empty():
		_detail_box.add_child(_label("关联", 10, GOLD))
		var ops := HBoxContainer.new()
		ops.add_theme_constant_override("separation", 4)
		for npc_id_v in related:
			var npc_id := String(npc_id_v)
			if npc_id.is_empty():
				continue
			var b := _op_button(_npc_name(npc_id), _on_relation_pressed.bind(npc_id))
			ops.add_child(b)
		_detail_box.add_child(ops)

	_detail_box.add_child(_hr())
	var tracking: bool = journal.is_tracked(id)
	var tb := Button.new()
	tb.name = "JournalTrackButton"
	tb.text = "取消追踪" if tracking else "追踪"
	tb.custom_minimum_size = Vector2(0, 24)
	tb.disabled = (not tracking) and journal.tracked_count() >= JOURNAL_SCRIPT.TRACK_LIMIT
	if tb.disabled:
		tb.text = "追踪已满（3）"
	tb.add_theme_font_size_override("font_size", _fs(10))
	tb.add_theme_stylebox_override("normal", _box(Color("24211b"), EDGE, 1, 3))
	tb.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	tb.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
	tb.add_theme_color_override("font_color", TEXT if not tb.disabled else DIM)
	tb.pressed.connect(_on_track.bind(id))
	_detail_box.add_child(tb)
	_detail_box.add_child(_label("已追踪 %d / %d" % [journal.tracked_count(), JOURNAL_SCRIPT.TRACK_LIMIT], 9, DIM))


# ---------------- 交互 ----------------
func _on_category(cat: String) -> void:
	_category = cat
	_selected = ""
	refresh()


func _on_place(place: String) -> void:
	_place = place
	_selected = ""
	refresh()


func _on_entry_selected(id: String) -> void:
	_selected = id
	_build_list()
	_build_detail()


func _on_track(id: String) -> void:
	var v: Variant = journal.toggle_track(id)
	if not (v is Dictionary):
		return
	var res: Dictionary = v
	if bool(res.get("ok", false)):
		var msg := "取消追踪「%s」" % journal.title_of(id)
		if bool(res.get("tracking", false)):
			msg = "已追踪「%s」" % journal.title_of(id)
		_toast(msg)
	else:
		_toast(String(res.get("reason", "追踪失败")))
	refresh()


func _on_relation_pressed(npc_id: String) -> void:
	if open_relation_callback.is_valid():
		open_relation_callback.call(npc_id)
		return
	_toast("关系页跳转还没接上（%s）" % npc_id)


func _npc_name(npc_id: String) -> String:
	if name_provider.is_valid():
		return String(name_provider.call(npc_id))
	return npc_id


func _on_handbook() -> void:
	handbook_requested.emit()
	_toast("江湖手札还没订成册，先记在江湖事里。")


func _toast(text: String) -> void:
	if toast_callback.is_valid():
		toast_callback.call(text)


# ---------------- 调试 / 自检 ----------------
func debug_set_category(cat: String) -> void:
	_category = cat
	_selected = ""
	refresh()


func debug_set_place(place: String) -> void:
	_place = place
	_selected = ""
	refresh()


func debug_select(id: String) -> void:
	_selected = id
	refresh()


func debug_track(id: String) -> void:
	_on_track(id)


func debug_discover_all() -> void:
	journal.discover_all(false)
	refresh()


# ---------------- 小控件 ----------------
func _status_color(status: String) -> Color:
	match status:
		JOURNAL_SCRIPT.ST_ACTIVE:
			return ACTIVE
		JOURNAL_SCRIPT.ST_DONE:
			return DIM
		JOURNAL_SCRIPT.ST_FAILED:
			return FAILED
		JOURNAL_SCRIPT.ST_UNACCEPTED:
			return DIM
	return CLUE


func _tab_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(48, 22)
	b.add_theme_font_size_override("font_size", _fs(10))
	b.add_theme_stylebox_override("normal", _box(Color("24211b"), EDGE, 1, 3))
	b.add_theme_stylebox_override("hover", _box(Color("4a4030"), Color("9d8a61"), 1, 3))
	b.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
	b.add_theme_color_override("font_color", DIM)
	b.pressed.connect(cb)
	return b


func _place_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 24)
	b.add_theme_font_size_override("font_size", _fs(10))
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_stylebox_override("normal", _box(Color("24211b"), EDGE, 1, 3))
	b.add_theme_stylebox_override("hover", _box(Color("4a4030"), Color("9d8a61"), 1, 3))
	b.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
	b.add_theme_color_override("font_color", TEXT)
	return b


func _op_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(48, 24)
	b.add_theme_font_size_override("font_size", _fs(10))
	b.add_theme_stylebox_override("normal", _box(Color("24211b"), EDGE, 1, 3))
	b.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	b.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
	b.add_theme_color_override("font_color", TEXT)
	b.pressed.connect(cb)
	return b


func _hr() -> ColorRect:
	var r := ColorRect.new()
	r.color = EDGE
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", _fs(size))
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _wrap_label(text: String, size: int, color: Color) -> Label:
	var lb := _label(text, size, color)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.custom_minimum_size = Vector2(0, 0)
	return lb


func _hide_scrollbar(scroll: ScrollContainer) -> void:
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


## 立即从场景树摘除再 queue_free：queue_free 延迟到帧末，同帧多次刷新会残留幽灵节点。
func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
