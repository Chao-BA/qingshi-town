extends CanvasLayer
## 炼丹 / 炼药界面（《炼丹小游戏.md》2026-12-16 落地，2026-12-24 一炉两用）：
##   3×3 三栏布局（同锻造工作台）。左「材料 · 药材」/ 中 3×3 合成表 + 丹炉动画 + 开炉按钮 /
##   右「丹方 / 药方」。石臼与杵、玄炁鼎同一工具既能炼丹也能炼药，按摆出的方子或主药材自动判定。
## 规则全在 AlchemyDB（纯函数）：本界面只负责「摆、点、显示」；
## 扣料 / 扣体力 / 掷骰 / 记方 / 存档全由 main._do_alchemy 做。

signal craft_requested(grid: Array)
signal closed

const ITEM_TIP_CARD := preload("res://scripts/item_tip_card.gd")

const SLOT := 44.0
const MAT_ICON := 26.0
const SIDE_W := 192.0
const MID_W := 200.0
const FX_H := 130.0  # 结果框加高；原先下面两行预测/状态文字改成屏幕中央 toast，腾出的高度全部给框
const FX_ICON_SIZE := 96.0  # 2026-12-16 用户要求：框内丹炉图再放大（框底不动，图居中）
const TOAST_HOLD := 0.9   # 中央提示停留
const TOAST_FADE := 1.6   # 缓缓淡出（比地图 toast 的 0.45s 慢很多）
const MAT_COLS := 3
const MAT_ROWS := 5

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color("14130f")
const SLOT_BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const GREEN := Color("8ce06a")
const RED := Color("c8705a")
const MED_BORDER := Color("487567")   # 药方青边，与丹方金边区分
const MED_TEXT := Color("b4e3d0")
const STAM_TRACK := Color("2a241c")
const STAM_FILL := Color("8fae6a")

var inventory: Inventory
var count_of: Callable = Callable()
var known: Array = []           # 已学会的丹方（会被 main 同步更新）
var recorded: Array = []        # 自由炼制成功记下的丹方组合
var tool_id := ""
var lv := 0
var med_lv := 0          # 医毒等级：出药时用它算品阶上限 / 成功率 / 经验
var _cur_kind := "pill"  # 随九宫格预测切换：pill=炼丹 / medicine=炼药

var _open := false
var _grid: Array = []
var _mat_cards: Array = []
var _slot_nodes: Array = []
var _recipe_rows: Array = []

var _title: Label
var _lv_label: Label
var _stam_bar: ProgressBar
var _stam_val: Label
var _craft_btn: Button
var _tip: Node
var _mat_box: GridContainer
var _mat_scroll: ScrollContainer
var _recipe_box: GridContainer
const RECIPE_COLS := 2       # 丹方列表固定两列（用户 2026-12-17 要求 2×N）
const RECIPE_CELL_W := 82.0
const RECIPE_CELL_H := 56.0
var _fx_panel: PanelContainer
var _fx_icon: TextureRect
# 屏幕中央提示：单独 CanvasLayer（比炼丹界面 layer=20 再高一层），文字缓缓淡出。
var _toast_layer: CanvasLayer
var _toast_box: VBoxContainer
var _toasts: Array = []
var _last_rate_msg := ""
var _busy := false
var _stamina_val := 0


func _ready() -> void:
	visible = false
	for i in AlchemyDB.MAX_SLOTS:
		_grid.append("")
	_build_ui()


func is_open() -> bool:
	return _open


func open(inv: Inventory, known_list: Array, recorded_list: Array, tool: String, lv_now: int, cf: Callable, med_lv_now: int = -1) -> void:
	inventory = inv
	if cf.is_valid():
		count_of = cf
	known = known_list.duplicate()
	recorded = recorded_list.duplicate(true)
	tool_id = tool
	lv = lv_now
	med_lv = lv_now if med_lv_now < 0 else med_lv_now
	_clear_grid()
	_open = true
	visible = true
	_busy = false
	_clear_toasts()
	if _toast_layer != null:
		_toast_layer.layer = layer + 1
		_toast_layer.visible = true
	if not inventory.changed.is_connected(_refresh):
		inventory.changed.connect(_refresh)
	_refresh()
	if _craft_btn != null:
		_craft_btn.disabled = false


func close() -> void:
	_open = false
	visible = false
	_clear_toasts()
	if _toast_layer != null:
		_toast_layer.visible = false
	if _tip != null:
		_tip.hide()
	closed.emit()


## 操作反馈走屏幕中央 toast，不再写在中栏固定文字里。
func set_status(msg: String) -> void:
	if msg != "":
		_show_toast(msg, GOLD)


func set_stamina(cur: int, max_v: int) -> void:
	_stamina_val = cur
	if _stam_bar != null:
		var mx := maxi(1, max_v)
		_stam_bar.max_value = mx
		_stam_bar.value = clampf(cur, 0, mx)
	if _stam_val != null:
		_stam_val.text = "%d/%d" % [cur, max_v]


## main 结算后同步：已学方子 / 记录的方子 / 炼丹与医毒等级都可能变了。
func sync_lists(known_list: Array, recorded_list: Array, lv_now: int, med_lv_now: int = -1) -> void:
	known = known_list.duplicate()
	recorded = recorded_list.duplicate(true)
	lv = lv_now
	med_lv = lv_now if med_lv_now < 0 else med_lv_now


## 开炉结果由 main 回灌：材料已扣，清空九宫格、播动画、写状态。
func show_result(ok: bool, msg: String) -> void:
	if msg != "":
		_show_toast(msg, GREEN if ok else RED)
	_clear_grid()
	_play_fx(ok)
	_busy = false
	_refresh()


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "AlchemyRoot"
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
	panel.name = "AlchemyPanel"
	panel.custom_minimum_size = Vector2(620, 384)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	center.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(m)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	m.add_child(col)

	col.add_child(_build_top())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	body.add_child(_build_materials())
	body.add_child(_build_grid_side())
	body.add_child(_build_recipes())
	col.add_child(_build_bottom())

	_tip = ITEM_TIP_CARD.new()
	_tip.name = "ItemTipCard"
	root.add_child(_tip)
	_build_toast_layer()


## 中央提示独立一层，盖在炼丹面板（layer=20）之上；整层不吃鼠标。
func _build_toast_layer() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "AlchemyToastLayer"
	_toast_layer.layer = 21
	add_child(_toast_layer)

	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_layer.add_child(holder)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center)

	_toast_box = VBoxContainer.new()
	_toast_box.name = "AlchemyToasts"
	_toast_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_toast_box.add_theme_constant_override("separation", 10)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_toast_box)


func _show_toast(msg: String, color: Color) -> void:
	if _toast_box == null or msg == "":
		return
	# 同一句话连发（例如连续点同一张丹方）就重开淡出，不叠一摞相同的字
	for i in range(_toasts.size() - 1, -1, -1):
		var e: Dictionary = _toasts[i]
		var old: Label = e.get("label") as Label
		if old != null and is_instance_valid(old) and old.text == msg:
			var old_tw: Tween = e.get("tween") as Tween
			if old_tw != null and old_tw.is_valid():
				old_tw.kill()
			_toasts.remove_at(i)
			old.queue_free()
	var lb := _label(msg, 14, color)
	lb.name = "AlchemyToast"
	lb.custom_minimum_size = Vector2(360, 0)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.modulate.a = 1.0
	_toast_box.add_child(lb)
	var tw := lb.create_tween()
	tw.tween_interval(TOAST_HOLD)
	tw.tween_property(lb, "modulate:a", 0.0, TOAST_FADE)
	tw.tween_callback(_drop_toast.bind(lb))
	_toasts.append({"label": lb, "tween": tw})
	# 最多 3 行，多了先撤最老的
	while _toasts.size() > 3:
		var first: Dictionary = _toasts[0]
		var ftw: Tween = first.get("tween") as Tween
		if ftw != null and ftw.is_valid():
			ftw.kill()
		var flb: Label = first.get("label") as Label
		if flb != null and is_instance_valid(flb):
			flb.queue_free()
		_toasts.pop_front()


func _drop_toast(lb: Label) -> void:
	for i in range(_toasts.size() - 1, -1, -1):
		var e: Dictionary = _toasts[i]
		if (e.get("label") as Label) == lb:
			_toasts.remove_at(i)
			break
	if is_instance_valid(lb):
		lb.queue_free()


func _clear_toasts() -> void:
	for e in _toasts:
		var tw: Tween = e.get("tween") as Tween
		if tw != null and tw.is_valid():
			tw.kill()
		var lb: Label = e.get("label") as Label
		if lb != null and is_instance_valid(lb):
			lb.queue_free()
	_toasts.clear()
	_last_rate_msg = ""


func _build_top() -> Control:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)

	_title = _label("炼丹", 13, GOLD)
	top.add_child(_title)

	_lv_label = _label("", 11, DIM)
	top.add_child(_lv_label)

	top.add_child(_build_stamina_bar())

	# 2026-12-23：把 × 顶到面板最右上角（与行囊顶栏一致）
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)

	var close_btn := Button.new()
	close_btn.name = "AlchemyClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	top.add_child(close_btn)
	return top


func _build_stamina_bar() -> Control:
	var row := HBoxContainer.new()
	row.name = "StaminaBar"
	row.add_theme_constant_override("separation", 4)

	var nm := _label("体力", 9, DIM)
	nm.custom_minimum_size = Vector2(24, 0)
	row.add_child(nm)

	_stam_bar = ProgressBar.new()
	_stam_bar.name = "StamBar"
	_stam_bar.custom_minimum_size = Vector2(78, 10)
	_stam_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stam_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stam_bar.show_percentage = false
	_stam_bar.min_value = 0.0
	_stam_bar.max_value = 1.0
	_stam_bar.value = 0.0
	_stam_bar.add_theme_stylebox_override("background", _box(STAM_TRACK, STAM_TRACK, 1, 2))
	_stam_bar.add_theme_stylebox_override("fill", _box(STAM_FILL, STAM_FILL, 0, 2))
	row.add_child(_stam_bar)

	_stam_val = _label("0/0", 9, TEXT)
	_stam_val.name = "StamVal"
	_stam_val.custom_minimum_size = Vector2(38, 0)
	_stam_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_stam_val)
	return row


func _build_materials() -> Control:
	var box := PanelContainer.new()
	box.name = "MatSide"
	box.custom_minimum_size = Vector2(SIDE_W, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	box.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(v)

	var head := _label("— 药材 · 背包里的 —", 11, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.name = "MatScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)
	_mat_scroll = scroll
	scroll.resized.connect(_fit_mat_cards)

	_mat_box = GridContainer.new()
	_mat_box.name = "MatGrid"
	_mat_box.columns = MAT_COLS
	_mat_box.add_theme_constant_override("h_separation", 5)
	_mat_box.add_theme_constant_override("v_separation", 5)
	scroll.add_child(_mat_box)
	return box


func _build_grid_side() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(MID_W, 0)
	v.add_theme_constant_override("separation", 4)

	var wrap := CenterContainer.new()
	var g := GridContainer.new()
	g.name = "AlchemyGrid"
	g.columns = 3
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	wrap.add_child(g)
	v.add_child(wrap)

	for i in AlchemyDB.MAX_SLOTS:
		var p := PanelContainer.new()
		p.name = "Slot%d" % i
		p.custom_minimum_size = Vector2(SLOT, SLOT)
		p.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 1, 3))
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(_on_slot_input.bind(i))
		var ic := TextureRect.new()
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(ic)
		g.add_child(p)
		_slot_nodes.append({"panel": p, "icon": ic, "id": ""})

	# 预测/状态两行已移到屏幕中央 toast（见 _refresh_rate / set_status），
	# 腾出的高度给下面的丹炉框，框底和「清空 / 开炉」按钮位置不动。
	v.add_child(_build_fx())

	var act_row := HBoxContainer.new()
	act_row.alignment = BoxContainer.ALIGNMENT_CENTER
	act_row.add_theme_constant_override("separation", 8)

	var clear_btn := Button.new()
	clear_btn.name = "AlchemyClear"
	clear_btn.text = "清空"
	clear_btn.custom_minimum_size = Vector2(48, 24)
	clear_btn.add_theme_font_size_override("font_size", 10)
	clear_btn.add_theme_stylebox_override("normal", _box(Color("3a3327"), SLOT_BORDER, 1, 3))
	clear_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	clear_btn.add_theme_color_override("font_color", TEXT)
	clear_btn.pressed.connect(_on_clear)
	act_row.add_child(clear_btn)

	_craft_btn = Button.new()
	_craft_btn.name = "AlchemyGo"
	_craft_btn.text = "开炉"
	_craft_btn.custom_minimum_size = Vector2(104, 26)
	_craft_btn.add_theme_font_size_override("font_size", 13)
	_craft_btn.add_theme_stylebox_override("normal", _box(Color("5a4020"), GOLD, 1, 3))
	_craft_btn.add_theme_stylebox_override("hover", _box(Color("6d4f28"), GOLD, 1, 3))
	_craft_btn.add_theme_stylebox_override("disabled", _box(Color("3a3327"), SLOT_BORDER, 1, 3))
	_craft_btn.add_theme_color_override("font_color", Color("f3e6c8"))
	_craft_btn.add_theme_color_override("disabled_color", DIM)
	_craft_btn.pressed.connect(_on_craft)
	act_row.add_child(_craft_btn)
	v.add_child(act_row)
	return v


## 丹炉动画条：纯装饰。石臼 = 石臼图 + 研磨晃动；玄炁鼎 = 鼎图 + 炉火。
func _build_fx() -> Control:
	_fx_panel = PanelContainer.new()
	_fx_panel.name = "AlchemyFx"
	_fx_panel.custom_minimum_size = Vector2(MID_W, FX_H)
	_fx_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fx_panel.add_theme_stylebox_override("panel", _box(Color("0f0e0b"), SLOT_BORDER, 1, 3))

	var stage := Control.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_panel.add_child(stage)

	var content := Control.new()
	content.anchor_top = 0.5
	content.anchor_bottom = 0.5
	content.offset_top = -FX_H / 2.0
	content.offset_bottom = FX_H / 2.0
	content.custom_minimum_size = Vector2(MID_W, FX_H)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(content)

	# 2026-12-24 用户定：工具图标摇晃时不要背景闪烁，故不再建 Glow 光斑层。

	_fx_icon = TextureRect.new()
	_fx_icon.name = "FxIcon"
	_fx_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fx_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_fx_icon.position = Vector2((MID_W - FX_ICON_SIZE) / 2.0, (FX_H - FX_ICON_SIZE) / 2.0)
	_fx_icon.size = Vector2(FX_ICON_SIZE, FX_ICON_SIZE)
	_fx_icon.pivot_offset = Vector2(FX_ICON_SIZE / 2.0, FX_ICON_SIZE / 2.0)
	_fx_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_fx_icon)
	return _fx_panel


func _build_recipes() -> Control:
	var box := PanelContainer.new()
	box.name = "RecipeSide"
	box.custom_minimum_size = Vector2(SIDE_W, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_bottom", 6)
	box.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(v)

	var head := _label("— 丹方 / 药方 · 会的都在这儿 —", 10, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	var legend := _label("金边＝丹方（炼丹）　青边＝药方（医毒）", 8, DIM)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(legend)

	var scroll := ScrollContainer.new()
	scroll.name = "RecipeScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)

	# 丹方两列网格，整组居中、格子固定尺寸，四周自然留边。
	var center := CenterContainer.new()
	center.name = "RecipeGridCenter"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	_recipe_box = GridContainer.new()
	_recipe_box.name = "RecipeList"
	_recipe_box.columns = RECIPE_COLS
	_recipe_box.add_theme_constant_override("h_separation", 4)
	_recipe_box.add_theme_constant_override("v_separation", 4)
	center.add_child(_recipe_box)
	return box


func _build_bottom() -> Control:
	var tip := _label("一炉两用：出丹走炼丹（体力 30），出药走医毒（体力 10）；按方必成，自由炼制成功率 = 50% + 对应技能等级×2%。失败得废丹。", 9, DIM)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return tip


# ---------------- 刷新 ----------------
func _refresh() -> void:
	if inventory == null:
		return
	var ev := AlchemyDB.evaluate(_grid, known, recorded, tool_id, lv, med_lv)
	var out_id := String(ev.get("out", ""))
	_cur_kind = AlchemyDB.kind_of(out_id)
	_title.text = AlchemyDB.action_label_of(out_id) + " · " + AlchemyDB.tool_name(tool_id)
	var use_lv := AlchemyDB.level_for(out_id, lv, med_lv)
	var cap := mini(AlchemyDB.skill_tier_cap(use_lv), AlchemyDB.tool_cap(tool_id))
	_lv_label.text = "炼丹 Lv%d · 医毒 Lv%d · 可炼至%s" % [lv, med_lv, AlchemyDB.tier_name(cap)]
	if _fx_icon != null:
		var style := String((AlchemyDB.TOOLS.get(tool_id, {}) as Dictionary).get("style", "mortar"))
		_fx_icon.texture = ItemDB.icon("xuanqi_ding" if style == "ding" else "stone_mortar")
	_refresh_materials()
	_refresh_slots()
	_refresh_recipes()
	_refresh_rate()


func _refresh_materials() -> void:
	for c in _mat_cards:
		var old := (c["panel"] as Control)
		_mat_box.remove_child(old)
		old.queue_free()
	_mat_cards.clear()
	var used := _used_counts()
	var ids: Array = []
	# 固定按五味顺序（酸苦甘辛咸毒）再按品阶从高到低，方便找
	var herb_ids: Array = AlchemyDB.HERB_FLAVOR.keys()
	herb_ids.sort_custom(func(a, b):
		var fa := AlchemyDB.FLAVORS.find(AlchemyDB.flavor_of(String(a)))
		var fb := AlchemyDB.FLAVORS.find(AlchemyDB.flavor_of(String(b)))
		if fa != fb:
			return fa < fb
		var ta := QualityDB.tier_index(String(a))
		var tb := QualityDB.tier_index(String(b))
		if ta != tb:
			return ta > tb
		return String(a) < String(b))
	for id0 in herb_ids:
		var id := String(id0)
		var have := int(count_of.call(id)) if count_of.is_valid() else inventory.count_of(id)
		if have <= 0:
			continue
		ids.append({"id": id, "left": have - int(used.get(id, 0))})
	var rows := maxi(int(ceil(ids.size() / float(MAT_COLS))), MAT_ROWS)
	for i in rows * MAT_COLS:
		var card: Dictionary
		if i < ids.size():
			var d: Dictionary = ids[i]
			card = _mat_card(String(d["id"]), int(d["left"]))
		else:
			card = _mat_empty()
		_mat_box.add_child(card["panel"])
		_mat_cards.append(card)
	_fit_mat_cards()
	if _mat_scroll != null and _mat_scroll.size.y <= 1.0:
		_fit_mat_cards.call_deferred()


func _fit_mat_cards() -> void:
	if _mat_scroll == null:
		return
	var h := _mat_scroll.size.y
	if h <= 1.0 or _mat_cards.is_empty():
		return
	var sep := 5.0
	var ch := (h - (MAT_ROWS - 1) * sep) / float(MAT_ROWS)
	ch = clampf(ch, 40.0, 72.0)
	for c in _mat_cards:
		(c["panel"] as Control).custom_minimum_size.y = ch


func _mat_empty() -> Dictionary:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(56, 45)
	p.add_theme_stylebox_override("panel", _box(Color("151310"), Color("2b261e"), 1, 3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return {"panel": p, "icon": null, "num": null, "id": ""}


func _mat_card(id: String, left: int) -> Dictionary:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(56, 45)
	p.add_theme_stylebox_override("panel",
		_box(SLOT_BG if left > 0 else Color("1a1713"), SLOT_BORDER, 1, 3))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	if _tip != null:
		p.mouse_entered.connect(_tip.show.bind(id))
		p.mouse_exited.connect(_tip.hide)
	p.gui_input.connect(_on_mat_input.bind(id))

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	# 2026-12-24 用户定：图标与文字整体在格内垂直居中，不再贴顶。
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)

	var ic := TextureRect.new()
	ic.texture = ItemDB.icon(id)
	ic.custom_minimum_size = Vector2(0, MAT_ICON)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)

	var num := _label("%s ×%d" % [AlchemyDB.flavor_of(id), left], 9, TEXT if left > 0 else DIM)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(num)
	return {"panel": p, "icon": ic, "num": num, "id": id}


func _refresh_slots() -> void:
	for i in _slot_nodes.size():
		var d: Dictionary = _slot_nodes[i]
		var id := String(_grid[i])
		d["id"] = id
		var ic: TextureRect = d["icon"]
		ic.texture = ItemDB.icon(id) if id != "" else null
		var p: PanelContainer = d["panel"]
		p.add_theme_stylebox_override("panel",
			_box(Color("241f17") if id != "" else SLOT_BG,
				Color("7a6a45") if id != "" else SLOT_BORDER, 1, 3))


func _refresh_recipes() -> void:
	# 先从容器摘掉旧格再释放，避免 queue_free 未生效时多出格子。
	for r in _recipe_rows:
		var p = r["panel"] if r is Dictionary and r.has("panel") else r
		if p is Control:
			if (p as Control).get_parent() == _recipe_box:
				_recipe_box.remove_child(p)
			p.queue_free()
	_recipe_rows.clear()
	if _tip != null:
		_tip.hide()
	var rows: Array = AlchemyDB.list_formulas(known, recorded, Callable(self, "_name_of"))
	# 丹方在前、药方在后，配合金/青边框与 [丹]/[药] 前缀分成两组
	rows.sort_custom(func(a, b):
		var ka := AlchemyDB.kind_of(String((a as Dictionary).get("out", "")))
		var kb := AlchemyDB.kind_of(String((b as Dictionary).get("out", "")))
		return ka == "pill" and kb == "medicine")

	for row0 in rows:
		var row: Dictionary = row0
		var out_id := String(row["out"])
		var tier := int(row["tier"])
		var is_med := AlchemyDB.kind_of(out_id) == "medicine"
		var use_lv := AlchemyDB.level_for(out_id, lv, med_lv)
		var cap := mini(AlchemyDB.skill_tier_cap(use_lv), AlchemyDB.tool_cap(tool_id))
		var gate := tier > cap
		if bool(row["recorded"]):
			gate = not AlchemyDB.recorded_ok((row.get("_rec", {}) as Dictionary), tool_id, lv, med_lv)
		var p := PanelContainer.new()
		p.name = "Recipe_" + out_id
		p.custom_minimum_size = Vector2(RECIPE_CELL_W, RECIPE_CELL_H)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel",
			_box(Color("1a1713") if gate else SLOT_BG, MED_BORDER if is_med else SLOT_BORDER, 1, 3))
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(_on_recipe_input.bind(row, gate))
		# 2026-12-17 用户要求：格子只留图标+名字，材料/品阶走悬停卡。
		if _tip != null:
			p.mouse_entered.connect(_tip.show_text.bind(_recipe_tip_text(row, tier, gate)))
			p.mouse_exited.connect(_tip.hide)
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(col)

		var ic := TextureRect.new()
		ic.texture = ItemDB.icon(out_id)
		ic.custom_minimum_size = Vector2(30, 30)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(ic)

		var nm_txt := ("[药]" if is_med else "[丹]") + ItemDB.display_name(out_id)
		if bool(row["recorded"]):
			nm_txt += "（记）"
		var nm := _label(nm_txt, 9, DIM if gate else (MED_TEXT if is_med else TEXT))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(nm)
		_recipe_box.add_child(p)
		_recipe_rows.append({"panel": p, "name": nm, "need": String(row["text"]), "row": row})

	if rows.is_empty():
		var hint := _label("还没学会方子。先在陈婆婆那儿买两张，或者自己抓药试炼——炼成一次就会记下来。", 10, DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(SIDE_W - 22, 40)
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_recipe_box.add_child(hint)
		_recipe_rows.append({"panel": hint, "name": hint, "need": "", "row": {}})
	elif rows.size() <= 1:
		var more := _label("（自由炼制 / 调配成功后，新方子会记在这里）", 9, DIM)
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		more.custom_minimum_size = Vector2(SIDE_W - 22, 22)
		more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_recipe_box.add_child(more)
		_recipe_rows.append({"panel": more, "name": more, "need": "", "row": {}})


## 丹方详情只在悬停时出现：材料 / 品阶 / 炼制要求（2026-12-17 用户要求）。
func _recipe_tip_text(row: Dictionary, tier: int, gate: bool) -> String:
	var out_id := String(row.get("out", ""))
	var lines: Array = [ItemDB.display_name(out_id) + " · " + AlchemyDB.tier_name(tier)]
	lines.append("分属：%s · %s（%s Lv%d · 体力 %d）" % [
		AlchemyDB.formula_kind_label(out_id), AlchemyDB.action_label_of(out_id),
		AlchemyDB.skill_name_of(out_id), AlchemyDB.level_for(out_id, lv, med_lv),
		AlchemyDB.stamina_of(out_id)])
	lines.append("材料：" + String(row.get("text", "")))
	if bool(row.get("recorded", false)):
		lines.append("来源：自由炼制记下的方子")
	lines.append("点击这一格自动摆料。")
	if gate:
		lines.append("品阶过高，眼下炼不了。")
	return "\n".join(lines)


func _refresh_rate() -> void:
	var ev: Dictionary = AlchemyDB.evaluate(_grid, known, recorded, tool_id, lv, med_lv)
	if not bool(ev.get("ok", false)):
		var gate_msg := String(ev.get("gate", ""))
		if gate_msg == "":
			_last_rate_msg = ""   # 回到空槽：下次摆出同样的丹方仍要提示
		_toast_rate(gate_msg, RED)
		_craft_btn.disabled = true
		return
	_toast_rate(String(ev.get("msg", "")), GREEN)
	_craft_btn.disabled = _busy


## 预测只在「有内容且和上一次不同」时弹一次，免得每点一下药材就刷屏。
func _toast_rate(msg: String, color: Color) -> void:
	if msg == "" or msg == _last_rate_msg:
		return
	if msg.begins_with("空着") or msg.begins_with("合成表还没凑成一条丹方"):
		return
	_last_rate_msg = msg
	_show_toast(msg, color)


func _grid_has_item() -> bool:
	for e in _grid:
		if String(e) != "":
			return true
	return false


func _used_counts() -> Dictionary:
	var used := {}
	for e in _grid:
		var id := String(e)
		if id != "":
			used[id] = int(used.get(id, 0)) + 1
	return used


# ---------------- 交互 ----------------
func _on_mat_input(event: InputEvent, id: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _busy:
		return
	var have := int(count_of.call(id)) if count_of.is_valid() else inventory.count_of(id)
	var used := int(_used_counts().get(id, 0))
	if used >= have:
		set_status("「%s」背包里就这么多，全摆上去了。" % ItemDB.display_name(id))
		return
	for i in _grid.size():
		if String(_grid[i]) == "":
			_grid[i] = id
			_refresh()
			return
	set_status("九宫格满了（最多 9 格）。先点格子里的药材收回。")


func _on_slot_input(event: InputEvent, i: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _busy:
		return
	if String(_grid[i]) == "":
		return
	_grid[i] = ""
	_refresh()


func _on_recipe_input(event: InputEvent, row: Dictionary, gate: bool) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _busy or row.is_empty():
		return
	var out_id := String(row.get("out", ""))
	if gate:
		set_status("「%s」品阶太高，眼下炼不了。" % ItemDB.display_name(out_id))
		return
	var need: Array = row.get("need", [])
	var grid: Array = AlchemyDB.layout_for_need(need, count_of)
	if grid.is_empty():
		set_status("材料不够：%s。" % String(row.get("text", "")))
		return
	_grid = grid
	_refresh()
	set_status("已按「%s」摆好，点开炉。" % ItemDB.display_name(out_id))


func _on_clear() -> void:
	if _busy:
		return
	_clear_grid()
	_refresh()


func _clear_grid() -> void:
	_grid.clear()
	for i in AlchemyDB.MAX_SLOTS:
		_grid.append("")


func _on_craft() -> void:
	if _busy:
		return
	var ev: Dictionary = AlchemyDB.evaluate(_grid, known, recorded, tool_id, lv, med_lv)
	if not bool(ev.get("ok", false)):
		set_status(String(ev.get("msg", "摆的药材对不上。")))
		return
	_busy = true
	_craft_btn.disabled = true
	craft_requested.emit(_grid.duplicate())


func _play_fx(ok: bool) -> void:
	# 2026-12-24：结果文字走屏幕中央 toast，工具图标只摇晃，不再闪背景光斑。
	_fx_icon.rotation = 0.0
	var tw := create_tween()
	tw.tween_property(_fx_icon, "rotation", deg_to_rad(-10.0 if ok else 12.0), 0.07)
	tw.tween_property(_fx_icon, "rotation", deg_to_rad(10.0 if ok else -12.0), 0.09)
	tw.tween_property(_fx_icon, "rotation", deg_to_rad(-6.0 if ok else 8.0), 0.07)
	tw.tween_property(_fx_icon, "rotation", 0.0, 0.09)


# ---------------- 小工具 ----------------
func _name_of(id: String) -> String:
	return ItemDB.display_name(id)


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
