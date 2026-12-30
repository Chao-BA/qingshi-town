extends Control
## 人物关系页（行囊的「关系」页签）：来源 `关系页面设计.md` 草案 v2。
##
## 本期（用户 2026-11-30 拍板）：
##   - 只做青石镇 → 普通居民档（王婶 / 陈婆婆 / 树下老者），三栏：树 / 人物列表 / 详情。
##   - 发现机制（隐藏制）：未发现的人物完全不出现在列表，顶部只显示「已识 X / 共 Y」。
##   - 数据由 main 注入 relationship（好感度全局唯一），本脚本只负责画 + 发操作请求。
##   - 送礼走 gift_requested 信号给 main（扣物品 + 加好感 + 存档都归 main），
##     交谈/切磋/邀请本期给占位反馈（talk_requested 信号，main 可后续接对话）。
##   - 势力声望与底栏声望两套独立；本期页面不显示势力声望（青石镇不设势力）。
##
## 配色/尺寸沿用 inventory_ui 的同一套（深木底 + 金边 + 米字），换页不换皮。

const REL_DATA := preload("res://scripts/relationship.gd")
const ITEM_DB := preload("res://scripts/item_db.gd")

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

signal gift_requested(npc_id: String, item_id: String)
signal talk_requested(npc_id: String, action: String)

var rel                      # relationship.gd 实例，由 main 注入；不注入则自建一份（自检/独立预览）
var inventory                # Inventory，由 main 注入，用于列available的礼物
var toast_callback: Callable

var _selected := ""          # 当前详情里的人物 id
var _state_open := false     # 沧淮州是否展开（展开才显示青石镇）
var _town_open := false      # 青石镇是否展开（展开才显示普通居民）
var _tree_box: VBoxContainer
var _list_box: VBoxContainer
var _detail_box: VBoxContainer
var _count_label: Label
var _list_rows: Array = []   # 人物列表行：[{id, panel, name, tier}]
var _gift_buttons: Array = []


func _ready() -> void:
	if rel == null:
		rel = REL_DATA.new()
	_build_ui()
	refresh()


## 由 inventory_ui 在挂页后注入（main 的数据此时已就位）。重复调用安全。
func setup(p_rel, p_inventory, p_toast: Callable) -> void:
	var changed_before: bool = rel != null and rel.has_signal("changed") and rel.changed.is_connected(refresh)
	if changed_before:
		rel.changed.disconnect(refresh)
	rel = p_rel
	inventory = p_inventory
	toast_callback = p_toast
	if rel != null and rel.has_signal("changed") and not rel.changed.is_connected(refresh):
		rel.changed.connect(refresh)
	refresh()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 5)
	add_child(page)

	# 顶栏：标题 + 面包屑 + 已识 X / Y
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(_label("人物关系", 13, GOLD))
	head.add_child(_label("沧淮州 › 青石镇", 10, DIM))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_count_label = _label("已识 0 / 3", 11, GOLD)
	head.add_child(_count_label)
	page.add_child(head)

	var rule := ColorRect.new()
	rule.color = EDGE
	rule.custom_minimum_size = Vector2(0, 1)
	page.add_child(rule)

	# 三栏：左树 / 中人物列表 / 右详情
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	page.add_child(body)

	_tree_box = VBoxContainer.new()
	_tree_box.name = "RelTree"
	_tree_box.custom_minimum_size = Vector2(104, 0)
	_tree_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_box.add_theme_constant_override("separation", 3)
	body.add_child(_tree_box)

	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(122, 0)
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", _box(PANEL, EDGE, 1, 3))
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 4)
	lm.add_theme_constant_override("margin_right", 4)
	lm.add_theme_constant_override("margin_top", 4)
	lm.add_theme_constant_override("margin_bottom", 4)
	list_panel.add_child(lm)
	var ls := ScrollContainer.new()
	ls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lm.add_child(ls)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 3)
	ls.add_child(_list_box)
	body.add_child(list_panel)

	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size = Vector2(196, 0)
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
	dm.add_child(ds)
	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 4)
	ds.add_child(_detail_box)
	body.add_child(detail_panel)


func refresh() -> void:
	if rel == null or _detail_box == null:
		return
	_count_label.text = "已识 %d / %d" % [rel.discovered_count(), rel.total_count()]
	_build_tree()
	_build_list()
	_build_detail()


## 左树：州（容器，不记值）› 青石镇 › 普通居民（带已发现人数）。
## 折叠制（用户 2026-11-30 要求）：默认全收起，只显示沧淮州 ▸；
## 点沧淮州展开才出青石镇 ▸；点青石镇展开才出普通居民。每层带下拉箭头。
func _build_tree() -> void:
	_clear_children(_tree_box)
	_tree_box.add_child(_tree_row("沧淮州", 0, false, true))
	if _state_open:
		_tree_box.add_child(_tree_row("青石镇", 1, false, true))
		if _town_open:
			_tree_box.add_child(_tree_row("普通居民", 2, true, false))


func _tree_row(text: String, _indent: int, selected: bool, expandable: bool) -> Control:
	var row := Button.new()
	# 下拉箭头：可展开节点显示 ▸（收起）/ ▾（展开），叶子（普通居民）不带箭头。
	row.text = ("%s %s" % [text, "▾" if _row_expanded(text) else "▸"]) if expandable else text
	# 层级不算文字偏移：文字仍水平居中，缩进靠整行按钮的左边距体现。
	row.alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.custom_minimum_size = Vector2(0, 24)
	var ml := MarginContainer.new()
	ml.set_anchors_preset(Control.PRESET_FULL_RECT)
	ml.add_theme_constant_override("margin_left", _indent * 12)
	ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ml.add_child(row)
	row.add_theme_font_size_override("font_size", _fs(11))
	row.add_theme_stylebox_override("normal", _box(PANEL if not selected else Color("3a3327"),
		EDGE if not selected else GOLD, 1, 3))
	row.add_theme_stylebox_override("hover", _box(Color("4a4030"), Color("9d8a61"), 1, 3))
	row.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
	row.add_theme_color_override("font_color", TEXT if selected else DIM)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := text
	row.pressed.connect(func(): _on_tree_pressed(t))
	return ml


func _row_expanded(text: String) -> bool:
	if text == "沧淮州":
		return _state_open
	if text == "青石镇":
		return _town_open
	return false


func _on_tree_pressed(text: String) -> void:
	# 点州/镇 = 展开或收起下一级（顺带把更深的层级收起，保持一致）；点居民 = 提示人数。
	if text == "沧淮州":
		_state_open = not _state_open
		if not _state_open:
			_town_open = false
		_build_tree()
		_build_list()
		_build_detail()
		return
	if text == "青石镇":
		_town_open = not _town_open
		_build_tree()
		_build_list()
		_build_detail()
		return
	if text == "普通居民":
		_toast("青石镇 · 普通居民 %d 人（已识 %d）" % [rel.total_count(), rel.discovered_count()])


## 中列表：只列已发现的人物（隐藏制，未发现不占位）。开局一个都没有 → 给一句提示。
## 层级联动（用户 12-01）：没展开到「普通居民」时整栏留空，展开后才显示列表。
func _build_list() -> void:
	_clear_children(_list_box)
	_list_rows.clear()
	if not _town_open:
		return
	var any := false
	for id in rel.ORDER:
		if not rel.is_discovered(id):
			continue
		any = true
		var v: int = rel.value_of(id)
		var row := Button.new()
		row.name = "RelRow_%s" % id
		var on: bool = id == _selected
		row.custom_minimum_size = Vector2(0, 40)
		row.add_theme_stylebox_override("normal", _box(PANEL if not on else Color("3a3327"),
			EDGE if not on else GOLD, 1, 3))
		row.add_theme_stylebox_override("hover", _box(Color("4a4030"), Color("9d8a61"), 1, 3))
		row.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
		# Button 不是 Container，子控件不会自动排版；必须铺满按钮再留内边距，
		# 否则 VBox 从按钮左上角 (0,0) 起画，名字会顶出框外（截图里王婶/陈婆婆被裁）。
		var mb := MarginContainer.new()
		mb.set_anchors_preset(Control.PRESET_FULL_RECT)
		mb.add_theme_constant_override("margin_left", 7)
		mb.add_theme_constant_override("margin_right", 6)
		mb.add_theme_constant_override("margin_top", 4)
		mb.add_theme_constant_override("margin_bottom", 3)
		mb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 1)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := _label(rel.name_of(id), 12, GOLD if on else TEXT)
		var tl := _label("%s %+d" % [rel.tier_of(v), v], 10, rel.tier_color(v))
		vb.add_child(nl)
		vb.add_child(tl)
		mb.add_child(vb)
		row.add_child(mb)
		row.pressed.connect(_on_person_selected.bind(id))
		_list_box.add_child(row)
		_list_rows.append({"id": id, "panel": row, "name": nl, "tier": tl})
	if not any:
		var empty := _label("还没有认识的人。\n到镇上跟人说话就能记进关系册。", 10, DIM)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty)


func _on_person_selected(id: String) -> void:
	_selected = id
	_build_list()
	_build_detail()


## 右详情：头像 + 名字 + 身份（阶段性文本）+ 所属 + 好感条 + 喜好 + 操作按钮。
func _build_detail() -> void:
	_clear_children(_detail_box)
	_gift_buttons.clear()
	# 层级联动：没展开到居民层时整栏留空；展开后默认选中第一个已发现的人显示介绍。
	if not _town_open:
		return
	if _selected.is_empty() or not rel.is_discovered(_selected):
		for id in rel.ORDER:
			if rel.is_discovered(id):
				_selected = id
				_build_list()
				break
	if _selected.is_empty() or not rel.is_discovered(_selected):
		var hint := _label("点左边的人物看详情。\n未结识的人不会出现在册子里。", 10, DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(hint)
		return
	var id := _selected
	var v: int = rel.value_of(id)

	# 头像 + 名字
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var portrait_path: String = rel.portrait_of(id)
	if not portrait_path.is_empty() and ResourceLoader.exists(portrait_path):
		var tex := TextureRect.new()
		tex.texture = load(portrait_path) as Texture2D
		tex.custom_minimum_size = Vector2(48, 58)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(tex)
	var name_col := VBoxContainer.new()
	name_col.add_theme_constant_override("separation", 2)
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_child(_label(rel.name_of(id), 14, GOLD))
	var tier_lb := _label("%s · %+d" % [rel.tier_of(v), v], 11, rel.tier_color(v))
	name_col.add_child(tier_lb)
	name_col.add_child(_label("所属：%s" % rel.org_of(id), 10, DIM))
	top.add_child(name_col)
	_detail_box.add_child(top)

	_detail_box.add_child(_hr())
	_detail_box.add_child(_wrap_label("身份：" + rel.identity_of(id), 10, TEXT))
	_detail_box.add_child(_wrap_label(rel.note_of(id), 10, DIM))

	# 好感条：−100~+100 映射到 0~100 的 ProgressBar；中点刻度在 50。
	_detail_box.add_child(_label("好感 −100 ~ +100", 10, GOLD))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 11)
	bar.min_value = -100.0
	bar.max_value = 100.0
	bar.value = float(v)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _box(Color("14130f"), EDGE, 1, 2))
	bar.add_theme_stylebox_override("fill", _box(rel.tier_color(v), rel.tier_color(v), 0, 2))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_box.add_child(bar)
	if v > 80:
		_detail_box.add_child(_label("至交 · 专属剧情已解锁", 10, rel.tier_color(v)))
	elif v >= 80:
		_detail_box.add_child(_wrap_label("信赖已满 · 日常到顶，须专属剧情突破 80", 9, DIM))

	_detail_box.add_child(_hr())
	# 喜好：显示物品名 + 背包持有数，点一下就送（送礼请求发给 main）。
	_detail_box.add_child(_label("喜好（点一下送礼）", 10, GOLD))
	var likes: Array = rel.likes_of(id)
	for item_id in likes:
		var have := 0
		if inventory != null:
			have = inventory.count_of(String(item_id))
		var b := Button.new()
		b.name = "Gift_%s" % item_id
		b.text = "%s ×%d" % [ITEM_DB.display_name(String(item_id)), have]
		b.add_theme_font_size_override("font_size", _fs(10))
		b.add_theme_stylebox_override("normal", _box(Color("24211b"), EDGE, 1, 3))
		b.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
		b.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
		b.add_theme_color_override("font_color", TEXT if have > 0 else DIM)
		b.pressed.connect(_on_gift.bind(id, String(item_id)))
		_detail_box.add_child(b)
		_gift_buttons.append(b)

	_detail_box.add_child(_hr())
	# 操作按钮：本期交谈走请求（main 可接对话），切磋/邀请给明确占位反馈。
	var ops := HBoxContainer.new()
	ops.add_theme_constant_override("separation", 4)
	ops.add_child(_op_button("交谈", func(): _request_talk(id, "talk")))
	ops.add_child(_op_button("切磋", func(): _request_talk(id, "spar")))
	ops.add_child(_op_button("邀请", func(): _request_talk(id, "invite")))
	_detail_box.add_child(ops)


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


func _on_gift(npc_id: String, item_id: String) -> void:
	if inventory == null or inventory.count_of(item_id) <= 0:
		_toast("背包里没有「%s」" % ITEM_DB.display_name(item_id))
		return
	gift_requested.emit(npc_id, item_id)


func _request_talk(npc_id: String, action: String) -> void:
	talk_requested.emit(npc_id, action)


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


## 立即从场景树摘除再 queue_free：queue_free 延迟到帧末，同帧多次刷新会残留幽灵节点。
func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _wrap_label(text: String, size: int, color: Color) -> Label:
	var lb := _label(text, size, color)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.custom_minimum_size = Vector2(0, 0)
	return lb


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


func _toast(text: String) -> void:
	if toast_callback.is_valid():
		toast_callback.call(text)


## 供自检/调试：选中某人、推进身份阶段后刷新。
func debug_select(id: String) -> void:
	_selected = id
	refresh()


## 供自检/截图：一键展开或收起整棵树（州 › 镇 › 居民）。
func debug_expand_tree(open_all: bool) -> void:
	_state_open = open_all
	_town_open = open_all
	_build_tree()
	_build_list()
	_build_detail()


## 供自检：只展开州、不展开镇的中间态（验证列表/详情仍空白）。
func debug_set_town_open(open_town: bool) -> void:
	_state_open = true
	_town_open = open_town
	_build_tree()
	_build_list()
	_build_detail()
