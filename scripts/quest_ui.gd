extends CanvasLayer
## 任务记事（J 键 / 右侧「任务」木牌打开）。
##
## 风格照行囊（inventory_ui.gd）：同一套深木底 + 金边 + 金/灰字，
## 左侧任务列表、右侧任务详情、底部状态条。
##
## 数据只读 QuestDB + main 的 quests 状态，不改任何东西 ——
## 接、交任务仍然只能通过跟 NPC 说话。这里只是"我该干什么"的一张纸。

signal closed

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const ROW_BG := Color("14130f")
const ROW_BG_ON := Color("2f2a20")
const BORDER := Color("4b4438")
const SEL_BORDER := Color("d8bb78")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

## 状态 → 字面/颜色，跟 HUD 那套配色对齐（进行中暖黄、已完成绿、没接灰）
const STATUS_TEXT := {0: "可打听", 1: "进行中", 2: "已完成"}
const STATUS_COLOR := {0: Color("8f8878"), 1: Color("e8d79a"), 2: Color("9fae83")}

const PANEL_W := 600.0
const PANEL_H := 330.0

var inventory: Inventory
var quests: Dictionary = {}     # 直接持有 main 的那份字典（引用），状态一变这里就能读到
var kills: Dictionary = {}      # 直接持有 main.enemy_kills（引用）：击杀类任务进度与敌人录同源

var _open := false
var _sel := ""                  # 当前选中的任务 id
var _rows: Array = []           # 当前列表里的任务 [{"qid","state","status"}]，供自检读
var _list_box: VBoxContainer
var _count_lb: Label
var _status: Label

var _d_title: Label
var _d_meta: Label
var _d_need: Label
var _d_reward: Label
var _d_note: Label


func _ready() -> void:
	layer = 20                  # 和行囊同层；两者不会同时开着（打开前互相关闭）
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


## 当前列出来的任务（顺序 = QuestDB.ORDER）。自检用它断言状态与进度。
func rows() -> Array:
	return _rows.duplicate()


func selected_id() -> String:
	return _sel


func open(inv: Inventory, state: Dictionary, kill_counts: Dictionary = {}) -> void:
	inventory = inv
	quests = state
	kills = kill_counts
	_open = true
	visible = true
	if inventory != null and not inventory.changed.is_connected(_refresh):
		inventory.changed.connect(_refresh)
	_sel = ""                   # 打开时自动选第一条，避免右边空着
	_refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


func toggle(inv: Inventory, state: Dictionary, kill_counts: Dictionary = {}) -> void:
	if _open:
		close()
	else:
		open(inv, state, kill_counts)


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.05, 0.68)
	root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_W, PANEL_H)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	col.add_child(_build_header())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	body.add_child(_build_list())
	body.add_child(_build_detail())

	col.add_child(_build_bottom())


## 顶栏：左边「记事 · 任务」，右边统计（进行中几条 / 已完成几条）
func _build_header() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 28)
	bar.add_theme_constant_override("separation", 6)

	var title := _label("记事 · 任务", 14, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(title)

	_count_lb = _label("", 10, DIM)
	_count_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_count_lb)
	# 2026-12-23 用户定全局口径：页面退出按钮一律右上角「×」
	var close_btn := Button.new()
	close_btn.name = "QuestClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	bar.add_child(close_btn)
	return bar


func _build_list() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(206, 0)
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 5)
	m.add_theme_constant_override("margin_top", 5)
	m.add_theme_constant_override("margin_right", 5)
	m.add_theme_constant_override("margin_bottom", 5)
	card.add_child(m)

	var scroll := ScrollContainer.new()
	scroll.name = "QuestScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 和行囊一样：滚动条藏掉，滚轮照样能翻
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	m.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.name = "QuestList"
	_list_box.add_theme_constant_override("separation", 4)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_box)
	return card


func _build_detail() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(240, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_bottom", 8)
	card.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	m.add_child(v)

	_d_title = _label("任务", 15, TEXT)
	v.add_child(_d_title)
	_d_meta = _label("", 10, DIM)
	v.add_child(_d_meta)

	var line := ColorRect.new()
	line.color = BORDER
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)

	v.add_child(_label("目标", 10, GOLD))
	_d_need = _label("", 11, TEXT)
	_d_need.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_need.custom_minimum_size = Vector2(0, 32)
	v.add_child(_d_need)

	v.add_child(_label("酬劳", 10, GOLD))
	_d_reward = _label("", 11, TEXT)
	_d_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_reward.custom_minimum_size = Vector2(0, 18)
	v.add_child(_d_reward)

	v.add_child(_label("备注", 10, GOLD))
	_d_note = _label("", 11, DIM)
	_d_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_d_note)
	return card


func _build_bottom() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 20)
	_status = _label("", 10, DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_status)
	return bar


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


# ---------------- 刷新 ----------------
func _refresh() -> void:
	if not _open or _list_box == null:
		return
	# remove_child 立刻生效，queue_free 要等帧末 —— 只 queue_free 的话
	# 这一帧里新旧两批行会同时挂在列表上，_rows 的下标也会跟节点错位
	for c in _list_box.get_children():
		_list_box.remove_child(c)
		c.queue_free()
	_rows.clear()

	var count_of := func(item: String) -> int:
		if item.begins_with("kill:"):
			return int(kills.get(item.substr(5), 0))
		return 0 if inventory == null else inventory.count_of(item)
	var state_of := func(qid: String) -> int: return int(quests.get(qid, QuestDB.Q0))

	for qid in QuestDB.ORDER:
		var st := int(quests.get(qid, QuestDB.Q0))
		# 还没解锁的（前置没做完）压根不出现在记事里，免得剧透下一环
		if st == QuestDB.Q0 and not QuestDB.available(qid, state_of):
			continue
		_rows.append({"qid": qid, "state": st, "status": String(STATUS_TEXT.get(st, ""))})

	# 先定选中项再画行，否则刚打开时"自动选第一条"的那条不会被高亮
	var found := false
	for e in _rows:
		if String(e["qid"]) == _sel:
			found = true
	if not found:
		_sel = String(_rows[0]["qid"]) if not _rows.is_empty() else ""

	for e in _rows:
		_list_box.add_child(_build_row(String(e["qid"]), int(e["state"])))

	if _rows.is_empty():
		var empty := _label("镇上还没有人托你办事。\n\n跟街上的人搭搭话，\n也许就有人开口。", 11, DIM)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(0, 70)
		_list_box.add_child(empty)

	var doing := 0
	var done := 0
	for e in _rows:
		if int(e["state"]) == QuestDB.Q1:
			doing += 1
		elif int(e["state"]) == QuestDB.Q2:
			done += 1
	_count_lb.text = "进行中 %d　已完成 %d" % [doing, done]
	_status.text = "J / Esc 关闭　·　左键点任务看详情"
	_refresh_detail(count_of)


func _build_row(qid: String, st: int) -> Control:
	var q: Dictionary = QuestDB.QUESTS.get(qid, {})
	var on := qid == _sel

	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 40)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
		SEL_BORDER if on else BORDER, 1, 2))
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.gui_input.connect(_on_row_input.bind(qid))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 5)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_right", 5)
	m.add_theme_constant_override("margin_bottom", 4)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(m)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)

	# 左边一道状态色条（行囊没有这个，但任务列表需要一眼分出进行中/已完成）
	var strip := ColorRect.new()
	strip.color = STATUS_COLOR.get(st, DIM)
	strip.custom_minimum_size = Vector2(3, 0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(strip)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)

	var title_color: Color = STATUS_COLOR.get(st, TEXT)
	v.add_child(_label(String(q.get("title", qid)), 12, title_color))
	var sub := "%s · %s" % [String(STATUS_TEXT.get(st, "")), String(q.get("giver_name", ""))]
	v.add_child(_label(sub, 9, DIM))
	return row


func _refresh_detail(count_of: Callable) -> void:
	var qid := _sel
	if qid == "" or not QuestDB.QUESTS.has(qid):
		_d_title.text = "任务"
		_d_title.add_theme_color_override("font_color", TEXT)
		_d_meta.text = ""
		_d_need.text = "点左边的任务，看看要做什么。"
		_d_reward.text = ""
		_d_note.text = ""
		return

	var q: Dictionary = QuestDB.QUESTS[qid]
	var st := int(quests.get(qid, QuestDB.Q0))
	_d_title.text = String(q.get("title", qid))
	_d_title.add_theme_color_override("font_color", STATUS_COLOR.get(st, TEXT))

	var giver := String(q.get("giver_name", ""))
	var turnin := String(q.get("turnin_name", giver))
	_d_meta.text = "%s　·　委托人 %s" % [String(STATUS_TEXT.get(st, "")), giver]

	# 需求可能是好几样（2026-12-10「一副新手套」要木材 × 3 + 绳子 × 1），统一走 QuestDB
	var needs: Array = QuestDB.needs_of(q)
	var sum := QuestDB.progress_sum(q, count_of)
	if st == QuestDB.Q0:
		_d_need.text = "尚未接取。去找%s打听一下。" % giver
	elif st == QuestDB.Q2:
		_d_need.text = "已交给%s。" % turnin
	elif not needs.is_empty():
		_d_need.text = "%s　（现有 %d）" % [
			QuestDB.needs_text(q, Callable(self, "_item_name")), int(sum["cur"])]
	else:
		_d_need.text = "——"

	var parts: Array = []
	for r in q.get("reward", []):
		var rd := r as Dictionary
		parts.append("%s × %d" % [ItemDB.display_name(String(rd.get("item", ""))), int(rd.get("count", 1))])
	_d_reward.text = "、".join(PackedStringArray(parts)) if not parts.is_empty() else "无"

	# 备注 = 背景交代 + 当前那句提示（hud 文案，和右上角任务条同一句，不再另写一份）
	var note := String(q.get("desc", ""))
	var hint := QuestDB.hud_text(qid, st, count_of)
	if hint != "":
		note += ("\n\n" if note != "" else "") + hint
	_d_note.text = note


func _item_name(id: String) -> String:
	return ItemDB.display_name(id)


# ---------------- 交互 ----------------
func _on_row_input(event: InputEvent, qid: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var count_of := func(item: String) -> int: return 0 if inventory == null else inventory.count_of(item)
	_sel = qid
	# 只换选中边框，不整块重建 —— 重建会丢掉刚点下的那一行，滚轮位置也会跳
	for i in _rows.size():
		var e: Dictionary = _rows[i]
		var row: Control = _list_box.get_child(i)
		if row == null:
			continue
		var on := String(e["qid"]) == qid
		row.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
			SEL_BORDER if on else BORDER, 1, 2))
	_refresh_detail(count_of)
