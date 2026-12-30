extends CanvasLayer
## 秤式以物换物面板（C 阶段 2026-12-21）：圆盘第 2 位「交易」打开（2026-12-23 放开到 6 位 NPC）。
## 布局：左=你的行囊、右=对方私物，中间一杆秤，秤下左右两个「秤盘」方框（可滚动）。
## 点左列表物品 → 从该叠拿 1 件进左盘（你付出）；点右列表物品 → 拿 1 件进右盘（对方付出）；
## 点盘里物品 → 放回 1 件。可反复点凑数量。秤称「估值」（卖价 × 件数），重的一端下沉；
## 默认不显示精确数字，只在底栏给定性提示。结算（转移/好感/声望/拒绝）由 main 接 trade_requested。
## 两列表上方各有「全部」筛选下拉：全部/装备/消耗品/材料/珍品（珍品按 other→treasure 小类）。
## 风格沿用 inventory_ui / npc_bag_ui：深木底 + 金边 + 32px 整数倍图标。

signal trade_requested(my_indices: Array, npc_indices: Array)
signal closed

const ITEM_STATS := preload("res://scripts/item_stats.gd")
const MARTIAL_SCRIPT := preload("res://scripts/martial.gd")

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color(0.078, 0.075, 0.059, 0.62)
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const SEL_BORDER := Color("d8bb78")

const SLOT := 36.0
const ICON := 32.0
const SLOT_OUT := SLOT + 3.0
const HIDDEN := ["copper_coin", "spirit_stone"]

const PANEL_W := 604.0
const PANEL_H := 364.0

var _open := false
var _npc_id := ""
var _display := ""
var _my_bag: Inventory = null
var _npc_bag: Inventory = null
var _my_picked: Dictionary = {}    # slot_index -> 选中件数（你付出），点一次 +1
var _npc_picked: Dictionary = {}   # slot_index -> 选中件数（对方付出），点一次 +1
var _my_filter := "all"            # 左列表筛选：all / equip / consum / material / treasure
var _npc_filter := "all"           # 右列表筛选

var _root: Control
var _title_lb: Label
var _hint_lb: Label
var _status_lb: Label
var _beam = null                   # ScaleBeam
var _my_list_grid: GridContainer
var _npc_list_grid: GridContainer
var _my_pan_grid: GridContainer
var _npc_pan_grid: GridContainer
var _my_pan_col: Control
var _npc_pan_col: Control
var _npc_col_title: Label
var _my_filter_btn: Button
var _npc_filter_btn: Button
var _my_filter_drop: PanelContainer       # 自定义下拉面板（宽度贴按钮、文字居中）
var _npc_filter_drop: PanelContainer

# 悬浮提示卡
var _tip_panel: Panel
var _tip_label: Label

## 秤杆：自绘，按倾角旋转。托盘（小横线）吊在秤杆两端下方随端点起落——
## 重的一端秤杆端点低、托盘也低；不会再出现「重端托盘反而翻到上面」。
class ScaleBeam extends Control:
	var tilt: float = 0.0
	var base_y_ratio: float = 0.46
	var max_tilt: float = 0.30
	var gold := Color("d8bb78")
	var dim := Color("8d836c")
	var wood := Color("6b5a3a")
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var cy := h * base_y_ratio
		var half := w * 0.42
		var a := clampf(tilt, -max_tilt, max_tilt)
		var lx := cx - cos(a) * half
		var ly := cy - sin(a) * half
		var rx := cx + cos(a) * half
		var ry := cy + sin(a) * half
		# 支柱（三角）：从顶点撑到控件底部
		var base_y := h - 6.0
		var tri := PackedVector2Array([
			Vector2(cx - 9, base_y), Vector2(cx + 9, base_y), Vector2(cx, cy + 2)])
		draw_colored_polygon(tri, wood)
		draw_line(Vector2(cx, cy + 2), Vector2(cx, base_y), dim, 1.0)
		# 秤杆
		draw_line(Vector2(lx, ly), Vector2(rx, ry), gold, 3.0)
		draw_circle(Vector2(cx, cy), 3.2, gold)
		# 两端垂绳 + 托盘：吊在各自端点正下方一段距离，随端点高低
		var drop := 15.0
		var lpan := ly + drop
		var rpan := ry + drop
		draw_line(Vector2(lx, ly), Vector2(lx, lpan), dim, 1.3)
		draw_line(Vector2(rx, ry), Vector2(rx, rpan), dim, 1.3)
		draw_line(Vector2(lx - 13, lpan), Vector2(lx + 13, lpan), gold, 2.0)
		draw_line(Vector2(rx - 13, rpan), Vector2(rx + 13, rpan), gold, 2.0)
	func set_tilt(t: float) -> void:
		tilt = clampf(t, -max_tilt, max_tilt)
		queue_redraw()


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


## my_inv：玩家主行囊；npc_inv：该 NPC 私物 Inventory。面板只读数据，选中只做标记。
func open(npc_id: String, display: String, my_inv: Inventory, npc_inv: Inventory) -> void:
	_npc_id = npc_id
	_display = display
	_my_bag = my_inv
	_npc_bag = npc_inv
	_my_picked.clear()
	_npc_picked.clear()
	_my_filter = "all"
	_npc_filter = "all"
	_anim_diff = 0.0
	if _bal_tween != null and _bal_tween.is_valid():
		_bal_tween.kill()
	_open = true
	visible = true
	_hide_filter_drops()
	# 重置筛选下拉到「全部」（文字手动回填）
	if _my_filter_btn != null:
		_my_filter_btn.text = "全部 ▾"
	if _npc_filter_btn != null:
		_npc_filter_btn.text = "全部 ▾"
	refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_hide_filter_drops()
	_hide_tip()
	closed.emit()


func refresh() -> void:
	if not _open or _root == null:
		return
	if _title_lb != null:
		_title_lb.text = "与 %s 交易" % _display
	if _npc_col_title != null:
		_npc_col_title.text = "%s 的私物" % _display
	_rebuild_lists()
	_update_scale()
	_hide_tip()


## 自检/结算用：当前两盘选中的「整叠」物品 [{id, count}]，按槽序。
func picked_my_items() -> Array:
	return _collect(_my_bag, _my_picked)


func picked_npc_items() -> Array:
	return _collect(_npc_bag, _npc_picked)


func picked_my_indices() -> Array:
	return _my_picked.keys()


func picked_npc_indices() -> Array:
	return _npc_picked.keys()


func _collect(bag: Inventory, picked: Dictionary) -> Array:
	var out: Array = []
	if bag == null:
		return out
	for idx in picked:
		var i := int(idx)
		if i >= 0 and i < bag.slots.size():
			var it: Dictionary = bag.slots[i]
			if not it.is_empty():
				# 选中件数：点一次 +1；bool true 会读成 1，兼容旧自检
				var n := int(picked[idx])
				n = maxi(1, mini(n, int(it["count"])))
				out.append({"id": String(it["id"]), "count": n, "slot": i})
	return out


## 单件估值：优先卖价（"这件东西值多少钱"），任务道具等卖价 0 的给保底估值，
## 免得私物里一堆东西上秤后是 0、秤永远不倾斜。口径与 main._trade_unit_value 一致。
const TRADE_FLOOR_VALUE := 4.0

func _value_of(items: Array) -> float:
	var v := 0.0
	for it in items:
		v += _unit_value(String(it["id"])) * int(it["count"])
	return v


func _unit_value(id: String) -> float:
	var sell := float(ItemDB.sell_price(id))
	return sell if sell > 0.0 else TRADE_FLOOR_VALUE


func _update_scale() -> void:
	var lv := _value_of(picked_my_items())     # 你付出
	var rv := _value_of(picked_npc_items())    # 对方付出
	var mx := maxf(maxf(lv, rv), 1.0)
	# 右盘重 → diff 正 → 右端下沉（屏幕 y 向下）。动画补间到目标，慢一点看得清。
	var target_diff := clampf((rv - lv) / mx, -1.0, 1.0)
	if _bal_tween != null and _bal_tween.is_valid():
		_bal_tween.kill()
	_bal_tween = create_tween()
	_bal_tween.set_trans(Tween.TRANS_CUBIC)
	_bal_tween.set_ease(Tween.EASE_OUT)
	_bal_tween.tween_property(self, "_anim_diff", target_diff, 0.55)
	# 定性提示（不显示精确数字）
	if _hint_lb != null:
		if lv <= 0.0 and rv <= 0.0:
			_hint_lb.text = "从两边列表点选物品放上秤盘 · 秤杆会朝重的一端倾斜"
			_hint_lb.add_theme_color_override("font_color", DIM)
		elif lv > rv * 1.15:
			_hint_lb.text = "这边沉些 —— 你多给了，掌柜会记你的好"
			_hint_lb.add_theme_color_override("font_color", Color("9fd18a"))
		elif rv > lv * 1.15:
			_hint_lb.text = "那边沉些 —— 你占了便宜，当心掌柜不依"
			_hint_lb.add_theme_color_override("font_color", Color("d89a7a"))
		else:
			_hint_lb.text = "两下里差不多 —— 算是公平交易"
			_hint_lb.add_theme_color_override("font_color", GOLD)


## 每帧把补间后的 _anim_diff 画到秤杆与两个秤盘框：重端下沉、轻端上抬。
func _process(_delta: float) -> void:
	if not _open:
		return
	var d := _anim_diff
	if _beam != null:
		_beam.set_tilt(d * _beam.max_tilt)
	# 秤盘框跟着端子上/下浮动，方向一致（右重→右框下沉）
	var amp := 10.0
	if _my_pan_col != null:
		_my_pan_col.position.y = _pan_base_y - d * amp
	if _npc_pan_col != null:
		_npc_pan_col.position.y = _pan_base_y + d * amp


var _pan_base_y: float = 0.0

# 秤的动画状态：_anim_diff 是归一化平衡差（右重为正），Tween 补间它，beam/pan 一起跟着动
var _anim_diff: float = 0.0
var _bal_tween = null

## 筛选下拉选项（全部两字，避免窄下拉里三字被截断）
## 消耗品大类拆成「消耗」「药物」两项：药物=consum→medicine，消耗=consum 里其余，
## 两项互斥且合起来覆盖整个消耗品大类（宝箱/配方/杂物都能在「消耗」里看到）。
const FILTERS := [
	{"id": "all",       "label": "全部"},
	{"id": "equip",     "label": "装备"},
	{"id": "use",       "label": "消耗"},
	{"id": "medicine",  "label": "药物"},
	{"id": "material",  "label": "材料"},
	{"id": "treasure",  "label": "珍品"},
]

func _rebuild_lists() -> void:
	_clear_grid(_my_list_grid)
	_clear_grid(_npc_list_grid)
	_clear_grid(_my_pan_grid)
	_clear_grid(_npc_pan_grid)
	if _my_bag != null:
		for i in _my_bag.slots.size():
			var it: Dictionary = _my_bag.slots[i]
			if it.is_empty():
				continue
			var id := String(it["id"])
			if HIDDEN.has(id):
				continue
			var total := int(it["count"])
			var take := mini(int(_my_picked.get(i, 0)), total)
			# 盘里：已选中的件数（放上去的部分）
			if take > 0:
				_make_slot(_my_pan_grid, id, take, "my_pan", i)
			# 列表：剩余没放上去的件数，且要过筛选
			var left := total - take
			if left > 0 and _match_filter(id, _my_filter):
				_make_slot(_my_list_grid, id, left, "my_list", i)
	if _npc_bag != null:
		for i in _npc_bag.slots.size():
			var it: Dictionary = _npc_bag.slots[i]
			if it.is_empty():
				continue
			var id := String(it["id"])
			if HIDDEN.has(id):
				continue
			var total := int(it["count"])
			var take := mini(int(_npc_picked.get(i, 0)), total)
			if take > 0:
				_make_slot(_npc_pan_grid, id, take, "npc_pan", i)
			var left := total - take
			if left > 0 and _match_filter(id, _npc_filter):
				_make_slot(_npc_list_grid, id, left, "npc_list", i)


## 分类筛选：all 全过；equip/material 按大分类；treasure 按 other→treasure 小类；
## 药物=consum→medicine；消耗=consum 里除药物外（宝箱/配方/杂物都归这里）。
func _match_filter(id: String, filt: String) -> bool:
	if filt == "all" or filt.is_empty():
		return true
	var cat := String(ItemMeta.category_of(id))
	if filt == "treasure":
		return cat == "other" and String(ItemMeta.sub_of(id)) == "treasure"
	if filt == "use":
		return cat == "consum" and String(ItemMeta.sub_of(id)) != "medicine"
	if filt == "medicine":
		return cat == "consum" and String(ItemMeta.sub_of(id)) == "medicine"
	return cat == filt


func _clear_grid(g: GridContainer) -> void:
	if g == null:
		return
	for c in g.get_children():
		c.queue_free()


func _make_slot(g: GridContainer, id: String, count: int, side: String, idx: int) -> void:
	if g == null:
		return
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(SLOT, SLOT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var qcolor := BORDER
	if QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
		qcolor = QualityDB.color_of(id)
	panel.add_theme_stylebox_override("panel", _box(SLOT_BG, qcolor, 1, 2))
	var body := Control.new()
	body.custom_minimum_size = Vector2(SLOT, SLOT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(body)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(ICON, ICON)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = (Vector2(SLOT, SLOT) - Vector2(ICON, ICON)) * 0.5
	icon.texture = ItemDB.icon(id)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(icon)
	var num := _label(str(count) if count > 1 else "", 10, Color("f2e6c8"))
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	num.add_theme_color_override("font_outline_color", Color("12140f"))
	num.add_theme_constant_override("outline_size", 3)
	num.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	num.offset_left = -24
	num.offset_top = -12
	num.offset_right = -2
	num.offset_bottom = -1
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(num)
	panel.gui_input.connect(_on_slot_input.bind(side, idx))
	panel.mouse_entered.connect(_on_slot_hover.bind(id))
	panel.mouse_exited.connect(_hide_tip)
	g.add_child(panel)


func _on_slot_input(event: InputEvent, side: String, idx: int) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	_hide_tip()
	match side:
		"my_list":
			var total := int(_my_bag.slots[idx]["count"]) if (_my_bag != null and idx < _my_bag.slots.size()) else 0
			_my_picked[idx] = mini(int(_my_picked.get(idx, 0)) + 1, total)
		"my_pan":
			var left := int(_my_picked.get(idx, 0)) - 1
			if left <= 0:
				_my_picked.erase(idx)
			else:
				_my_picked[idx] = left
		"npc_list":
			var total := int(_npc_bag.slots[idx]["count"]) if (_npc_bag != null and idx < _npc_bag.slots.size()) else 0
			_npc_picked[idx] = mini(int(_npc_picked.get(idx, 0)) + 1, total)
		"npc_pan":
			var left := int(_npc_picked.get(idx, 0)) - 1
			if left <= 0:
				_npc_picked.erase(idx)
			else:
				_npc_picked[idx] = left
	refresh()


## 点「全部 ▾」按钮：把自定义下拉面板弹在按钮正下方，宽度严格贴按钮。
func _on_filter_pressed(side: String) -> void:
	var btn: Button = _my_filter_btn if side == "my_list" else _npc_filter_btn
	var drop: PanelContainer = _my_filter_drop if side == "my_list" else _npc_filter_drop
	if btn == null or drop == null:
		return
	# 先收起另一侧
	var other: PanelContainer = _npc_filter_drop if side == "my_list" else _my_filter_drop
	if other != null:
		other.visible = false
	if drop.visible:
		drop.visible = false
		return
	# 宽度严格等于按钮，左端对齐按钮左端，弹在按钮正下方
	drop.custom_minimum_size.x = btn.size.x
	var pos := btn.global_position + Vector2(0, btn.size.y)
	drop.global_position = pos
	drop.visible = true


func _hide_filter_drops() -> void:
	if _my_filter_drop != null:
		_my_filter_drop.visible = false
	if _npc_filter_drop != null:
		_npc_filter_drop.visible = false


## 筛选下拉切换：fid 对应 FILTERS[].id，side 决定筛哪一列。
func _on_filter_selected(fid: String, side: String) -> void:
	if side == "my_list":
		_my_filter = fid
		if _my_filter_btn != null:
			_my_filter_btn.text = "%s ▾" % _filter_label(fid)
	else:
		_npc_filter = fid
		if _npc_filter_btn != null:
			_npc_filter_btn.text = "%s ▾" % _filter_label(fid)
	_hide_filter_drops()
	_hide_tip()
	_rebuild_lists()


func _filter_label(fid: String) -> String:
	for f in FILTERS:
		if String(f["id"]) == fid:
			return String(f["label"])
	return "全部"


# ---------------- 构建 ----------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.42)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close())
	_root.add_child(dim)

	var box := PanelContainer.new()
	box.name = "TradePanel"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -PANEL_W * 0.5
	box.offset_right = PANEL_W * 0.5
	box.offset_top = -PANEL_H * 0.5
	box.offset_bottom = PANEL_H * 0.5
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	_root.add_child(box)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_top", 9)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_bottom", 9)
	box.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	m.add_child(v)

	# 标题栏
	var head := HBoxContainer.new()
	_title_lb = _label("", 15, GOLD)
	_title_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title_lb)
	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 24)
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("2a251d"), BORDER, 1, 2))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	v.add_child(head)

	# 三栏
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 8)
	v.add_child(cols)

	cols.add_child(_build_source_col("你的行囊", "my_list"))

	var center := VBoxContainer.new()
	center.custom_minimum_size = Vector2(268, 0)
	center.add_theme_constant_override("separation", 2)
	cols.add_child(center)

	_beam = ScaleBeam.new()
	_beam.name = "ScaleBeam"
	_beam.custom_minimum_size = Vector2(268, 62)
	_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_beam)

	var pans := HBoxContainer.new()
	pans.add_theme_constant_override("separation", 8)
	pans.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(pans)

	_my_pan_col = _build_pan_col("你付出")
	_npc_pan_col = _build_pan_col("对方付出")
	pans.add_child(_my_pan_col)
	pans.add_child(_npc_pan_col)
	_pan_base_y = _my_pan_col.position.y

	cols.add_child(_build_source_col("的私物", "npc_list"))

	# 底栏：定性提示 + 状态 + 成交
	_hint_lb = _label("", 11, DIM)
	_hint_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_hint_lb)

	var foot := HBoxContainer.new()
	_status_lb = _label("点物品上秤 · 再点放回 · Esc 离开", 10, DIM)
	_status_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_status_lb)
	var ok := Button.new()
	ok.name = "ConfirmBtn"
	ok.text = "成交"
	ok.custom_minimum_size = Vector2(64, 26)
	ok.add_theme_stylebox_override("normal", _box(Color("4a4030"), GOLD, 1, 3))
	ok.add_theme_color_override("font_color", GOLD)
	ok.pressed.connect(_on_confirm)
	foot.add_child(ok)
	v.add_child(foot)

	_build_tip()


func _build_source_col(title: String, side: String) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(150, 0)
	col.add_theme_constant_override("separation", 4)
	# 标题行：左侧标题 + 右侧「全部」筛选下拉
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	var lb := _label(title, 9, GOLD)
	lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(lb)
	# 普通 Button + 文字内嵌箭头「▾」：OptionButton 有 64px 硬底最小宽、箭头独立占列，
	# 会把「全部」和箭头撑开一大截；这里把箭头直接写进文本，框只按内容收紧。
	var filt := Button.new()
	filt.name = "Filter_%s" % side
	filt.text = "全部 ▾"
	filt.custom_minimum_size = Vector2(0, 16)
	filt.add_theme_font_size_override("font_size", 9)
	filt.add_theme_color_override("font_color", TEXT)
	var filt_sb := _box(Color("2a251d"), BORDER, 1, 2)
	filt_sb.content_margin_left = 5
	filt_sb.content_margin_right = 5
	filt_sb.content_margin_top = 2
	filt_sb.content_margin_bottom = 2
	filt.add_theme_stylebox_override("normal", filt_sb)
	filt.add_theme_stylebox_override("hover", _box(Color("3a3327"), GOLD, 1, 2))
	filt.add_theme_stylebox_override("pressed", _box(Color("3a3327"), GOLD, 1, 2))
	# 自定义下拉：Godot 4.7 的 PopupMenu 无文字对齐接口，选项只能左对齐；
	# 改用一组居中 Button，宽度由 _on_filter_pressed 严格设成触发按钮宽度。
	var drop := PanelContainer.new()
	drop.name = "FilterDrop_%s" % side
	drop.visible = false
	drop.mouse_filter = Control.MOUSE_FILTER_STOP
	drop.add_theme_stylebox_override("panel", _box(INNER, GOLD, 1, 2))
	var drop_v := VBoxContainer.new()
	drop_v.add_theme_constant_override("separation", 0)
	drop.add_child(drop_v)
	for f in FILTERS:
		var it := Button.new()
		it.text = String(f["label"])
		it.alignment = HORIZONTAL_ALIGNMENT_CENTER   # 选项文字居中
		it.custom_minimum_size = Vector2(0, 16)
		it.add_theme_font_size_override("font_size", 9)
		it.add_theme_color_override("font_color", TEXT)
		it.add_theme_color_override("font_hover_color", GOLD)
		it.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		it.add_theme_stylebox_override("hover", _box(Color("3a3327"), GOLD, 1, 2))
		it.add_theme_stylebox_override("pressed", _box(Color("3a3327"), GOLD, 1, 2))
		it.pressed.connect(_on_filter_selected.bind(String(f["id"]), side))
		drop_v.add_child(it)
	# 挂到 _root 而非按钮下：避免被列表面板裁剪，且用全局坐标定位
	_root.add_child(drop)
	if side == "my_list":
		_my_filter_drop = drop
	else:
		_npc_filter_drop = drop
	filt.pressed.connect(_on_filter_pressed.bind(side))
	head.add_child(filt)
	if side == "my_list":
		_my_filter_btn = filt
	else:
		_npc_filter_btn = filt
	col.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 214)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "%sGrid" % side
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	grid.custom_minimum_size = Vector2(3 * SLOT_OUT, 0)
	scroll.add_child(grid)
	if side == "my_list":
		_my_list_grid = grid
	else:
		_npc_list_grid = grid
		_npc_col_title = lb
	return col


func _build_pan_col(title: String) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(126, 0)
	col.add_theme_constant_override("separation", 3)
	var lb := _label(title, 10, GOLD)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(lb)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	# 空框也画个底，提示这是秤盘
	scroll.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	grid.custom_minimum_size = Vector2(3 * SLOT_OUT, 0)
	scroll.add_child(grid)
	if title == "你付出":
		_my_pan_grid = grid
	else:
		_npc_pan_grid = grid
	return col


func _on_confirm() -> void:
	if _my_picked.is_empty() and _npc_picked.is_empty():
		set_status("两边都还没放东西。")
		return
	trade_requested.emit(picked_my_indices(), picked_npc_indices())


func set_status(msg: String) -> void:
	if _status_lb != null:
		_status_lb.text = msg


# ---------------- 悬浮提示卡 ----------------

func _build_tip() -> void:
	_tip_panel = Panel.new()
	_tip_panel.name = "TradeItemTip"
	_tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_panel.z_index = 100
	_tip_panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SEL_BORDER, 1, 3))
	_tip_label = Label.new()
	_tip_label.position = Vector2(10, 7)
	_tip_label.custom_minimum_size = Vector2(340, 0)
	_tip_label.add_theme_font_size_override("font_size", 12)
	_tip_label.add_theme_color_override("font_color", TEXT)
	_tip_label.add_theme_color_override("font_outline_color", Color("100f0c"))
	_tip_label.add_theme_constant_override("outline_size", 0)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_panel.add_child(_tip_label)
	_tip_panel.visible = false
	_root.add_child(_tip_panel)


func _on_slot_hover(id: String) -> void:
	if id.is_empty():
		_hide_tip()
		return
	_tip_label.text = _item_tip_text(id)
	var h := _tip_label.get_combined_minimum_size().y
	_tip_label.size = Vector2(340.0, h)
	_tip_panel.size = Vector2(360.0, h + 14.0)
	_tip_panel.visible = true
	_place_tip()


func _place_tip() -> void:
	if _tip_panel == null or not _tip_panel.visible:
		return
	var vp := get_viewport()
	var mp: Vector2 = vp.get_mouse_position()
	var rect: Rect2 = vp.get_visible_rect()
	var sz: Vector2 = _tip_panel.size
	var x: float = mp.x + 18.0
	var y: float = mp.y + 18.0
	if x + sz.x > rect.end.x - 8.0:
		x = mp.x - sz.x - 18.0
	if y + sz.y > rect.end.y - 8.0:
		y = mp.y - sz.y - 18.0
	x = clampf(x, 8.0, maxf(8.0, rect.end.x - sz.x - 8.0))
	y = clampf(y, 8.0, maxf(8.0, rect.end.y - sz.y - 8.0))
	_tip_panel.global_position = Vector2(x, y)


func _hide_tip() -> void:
	if _tip_panel != null:
		_tip_panel.visible = false


func _item_tip_text(id: String) -> String:
	var head := ItemDB.display_name(id)
	var qfull := QualityDB.full_label(id)
	if qfull != "":
		head += " · " + qfull
	var meta := ItemMeta.full_label_of(id)
	var lines: Array = [head, meta]
	var rows: Array = ITEM_STATS.display_rows(id)
	if MARTIAL_SCRIPT.has_martial(id):
		rows = MARTIAL_SCRIPT.new().detail_rows(id)
	if not rows.is_empty():
		var parts: Array = []
		for r in rows:
			parts.append("%s %s" % [String(r["label"]), String(r["value"])])
		lines.append("　".join(parts))
	var desc := ItemDB.description(id)
	if not desc.is_empty():
		lines.append("")
		lines.append(desc)
	return "\n".join(lines)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F:
			close()
			get_viewport().set_input_as_handled()


# ---------------- 静态小工具 ----------------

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
	return lb
