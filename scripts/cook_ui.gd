extends CanvasLayer
## 烹饪界面（2026-12-15《烹饪小游戏.md》）：独立界面，参考工作台但不完全一样。
## 布局两列（2026-12-15 用户指定）：
##   左列 = 3×3 合成表（上）+ 篝火大图 gouhuo1.png（中）+ 开始烹饪按钮（下）；
##   右列 = 材料表（上）+ 配方表（下），两块面板同样大小、纵向平分。
## 判定/等级门槛全在 CraftDB（skill=cook 的菜谱，100% 成功不掷骰）；
##   扣料/扣体力/加经验/产出由 main._do_craft 做，本界面只负责"摆、点、显示"。
##
## 交互同锻造：点食材入格、点格取回、点配方自动摆放；材料恰好匹配才成。

signal craft_requested(grid: Array)
signal closed

const ITEM_TIP_CARD := preload("res://scripts/item_tip_card.gd")

# 2026-12-15 用户反馈"页面太大、没显示全"：视口只有 640×400（工程 display），
# 原面板 720×470 直接超出被裁。整体收到 620×384（与 workbench craft_ui 同一口径），
# 格子/食材卡/图片/按钮同步缩小，保证整套 UI 在视口内完整可见。
const SLOT := 34.0
const SIDE_W := 190.0      # 左块：篝火建筑（收窄，把宽度让给右侧两栏）
const MAT_COLS := 5        # 材料表列数（参考锻造：网格 + 空位补暗格，滚动条不显示）
const MAT_ROWS := 3        # 材料表至少铺满几行（5×3 = 15 格）
# 2026-12-16：材料格改小并居中；之前按面板宽度撑满，格子显得过大。
const MAT_CARD_W := 60.0
const MAT_CARD_H := 46.0
# 2026-12-17：菜谱改 3×4 网格（图标在上、名字在下），多放空格子并可上下滑动。
const RECIPE_COLS := 3
const RECIPE_SLOTS := 12
const RECIPE_CELL_W := 112.0
const RECIPE_CELL_H := 62.0
const RECIPE_GAP := 8.0
# 2026-12-17：左上九宫格框 / 左下烹饪框统一内边距 8px。
const PANE_PAD := 8.0
const TOAST_HOLD := 0.9   # 2026-12-16：中央提示停留（同锻造/炼丹）
const TOAST_FADE := 1.6   # 缓缓淡出
# 2026-12-24：菜谱列表直接用产出物自身图标（野菜汤用 veg_soup.png、狼肉土豆煲用 wolf_stew.png）；
# 行囊里的「食谱」道具才按细类共用食谱图。
const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color("14130f")
const SLOT_BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const GREEN := Color("8ce06a")
const RED := Color("c8705a")
const FIRE := Color("e08a3c")
# 体力条配色：与左上角状态牌 status_hud.gd / 锻造页同一套（2026-12-16 用户要求两页顶部统一）
const STAM_TRACK := Color("2a241c")
const STAM_FILL := Color("8fae6a")

var inventory: Inventory
var count_of: Callable = Callable()     # main._count_any
var known: Array = []                   # 已知配方 id
var levels: Dictionary = {}             # {"cook": 0}
var recorded: Array = []                # 自由搭配成功后记下的配法 [{need, out}]

var _open := false
var _grid: Array = []
var _slot_nodes: Array = []
var _mat_nodes: Array = []
var _recipe_rows: Array = []
var _recipe_placeholders: Array = []   # 3×4 网格里的空白占位格
var _tip: Node                         # 材料格悬停介绍卡（item_tip_card）

var _title: Label
var _lv_label: Label
var _stam_bar: ProgressBar
var _stam_val: Label
var _rate_label: Label                  # 自由搭配预测行（空着时不显示）
var _craft_btn: Button
var _clear_btn: Button
# 2026-12-16：所有反馈走屏幕中央 toast，篝火框内不再留固定状态文字。
var _toast_layer: CanvasLayer
var _toast_box: VBoxContainer
var _toasts: Array = []

var _stamina_val := 0
var _stamina_max_v := 0
var _busy := false


func _ready() -> void:
	visible = false
	for i in CraftDB.MAX_SLOTS:
		_grid.append("")
	_build_ui()


func is_open() -> bool:
	return _open


func open(inv: Inventory, known_list: Array, recorded_list: Array,
		level_map: Dictionary, cf: Callable) -> void:
	inventory = inv
	if cf.is_valid():
		count_of = cf
	known = known_list.duplicate()
	recorded = recorded_list.duplicate(true)
	levels = level_map.duplicate()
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


## main 结算后同步：学会的菜谱 / 记下的自由配法 / 烹饪等级都可能变了。
func sync_lists(known_list: Array, recorded_list: Array, level_map: Dictionary) -> void:
	known = known_list.duplicate()
	recorded = recorded_list.duplicate(true)
	levels = level_map.duplicate()


func close() -> void:
	_open = false
	visible = false
	_clear_toasts()
	if _toast_layer != null:
		_toast_layer.visible = false
	if _tip != null:
		_tip.hide()
	closed.emit()


## 2026-12-16：反馈走屏幕中央悬浮提示，缓缓淡出，不再占篝火框固定行。
func set_status(msg: String) -> void:
	if msg != "":
		_show_toast(msg, GOLD)


## 合成结果由 main 回灌：materials 已扣，清空九宫格、结果走中央 toast。
func show_result(ok: bool, msg: String) -> void:
	if msg != "":
		_show_toast(msg, GREEN if ok else RED)
	_clear_grid()
	_busy = false
	_refresh()


func set_stamina(cur: int, max_v: int) -> void:
	_stamina_val = cur
	_stamina_max_v = max_v
	if _stam_bar != null:
		var mx := maxi(1, max_v)
		_stam_bar.max_value = mx
		_stam_bar.value = clampf(cur, 0, mx)
	if _stam_val != null:
		_stam_val.text = "%d/%d" % [cur, max_v]


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "CookRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.05, 0.70)
	root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "CookPanel"
	panel.custom_minimum_size = Vector2(620, 384)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 5))
	center.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(m)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	m.add_child(col)
	col.add_child(_build_top())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	# 左列：合成表（上）→ 篝火（中）→ 开始烹饪（下）
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(SIDE_W, 0)
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	left.add_child(_build_grid_side())
	left.add_child(_build_fire_side())

	# 右列：材料表 + 配方表，两块同样大小（纵向平分）
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	right.add_child(_build_mat_side())
	right.add_child(_build_recipe_side())

	# 材料格悬停介绍卡：挂在 root 最上层，与锻造页/行囊同一套。
	_tip = ITEM_TIP_CARD.new()
	_tip.name = "ItemTipCard"
	root.add_child(_tip)
	_build_toast_layer()


## 中央提示独立一层，盖在烹饪面板（layer=20）之上；整层不吃鼠标。
func _build_toast_layer() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "CookToastLayer"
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
	_toast_box.name = "CookToasts"
	_toast_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_toast_box.add_theme_constant_override("separation", 10)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_toast_box)


func _show_toast(msg: String, color: Color) -> void:
	if _toast_box == null or msg == "":
		return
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
	lb.name = "CookToast"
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


## 顶栏（2026-12-16 用户要求与锻造页统一；2026-12-23 退出按钮统一右上角 ×）：标题 + 等级 + 体力条 + ×。
func _build_top() -> Control:
	var top := HBoxContainer.new()
	top.name = "CookTop"
	top.add_theme_constant_override("separation", 8)

	_title = _label("工作台 · 烹饪台", 13, GOLD)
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
	close_btn.name = "CookClose"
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


## 顶栏体力条：[体力] [ProgressBar] [当前/上限]。与锻造页/状态牌同一套配色。
func _build_stamina_bar() -> Control:
	var row := HBoxContainer.new()
	row.name = "StaminaBar"
	row.add_theme_constant_override("separation", 4)

	var nm := _label("体力", 9, DIM)
	nm.custom_minimum_size = Vector2(24, 0)
	row.add_child(nm)

	_stam_bar = ProgressBar.new()
	_stam_bar.name = "StamBar"
	_stam_bar.custom_minimum_size = Vector2(70, 10)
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


## 左中：篝火大图 + 操作反馈 + 按钮行（清除/开始烹饪）。
func _build_fire_side() -> Control:
	var wrap := PanelContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 4))
	# 2026-12-17：内容离边框留 8px，按钮和篝火图不再贴边。
	var pad := MarginContainer.new()
	pad.name = "FirePad"
	pad.add_theme_constant_override("margin_left", PANE_PAD)
	pad.add_theme_constant_override("margin_top", PANE_PAD)
	pad.add_theme_constant_override("margin_right", PANE_PAD)
	pad.add_theme_constant_override("margin_bottom", PANE_PAD)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_child(v)

	var title := _label("烹 饪", 14, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	var fire := TextureRect.new()
	fire.texture = load("res://assets/campfire.png") as Texture2D
	fire.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fire.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fire.custom_minimum_size = Vector2(0, 80)
	fire.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fire)

	# 2026-12-16 用户要求：反馈改成屏幕中央悬浮淡出，篝火框内不再留固定状态行。

	# 2026-12-16 用户要求：按钮按锻造页模板统一（同一套配色/尺寸），
	# 清空 + 开工同一行，居中；清空按钮做小一点。
	var act_row := HBoxContainer.new()
	act_row.name = "CookActions"
	act_row.alignment = BoxContainer.ALIGNMENT_CENTER
	act_row.add_theme_constant_override("separation", 8)

	_clear_btn = Button.new()
	_clear_btn.name = "CookClear"
	_clear_btn.text = "清除"
	_clear_btn.custom_minimum_size = Vector2(48, 24)
	_clear_btn.add_theme_font_size_override("font_size", 10)
	_clear_btn.add_theme_stylebox_override("normal", _box(Color("3a3327"), SLOT_BORDER, 1, 3))
	_clear_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	_clear_btn.add_theme_color_override("font_color", TEXT)
	_clear_btn.pressed.connect(_on_clear)
	act_row.add_child(_clear_btn)

	_craft_btn = Button.new()
	_craft_btn.name = "CookGo"
	_craft_btn.text = "开始烹饪"
	_craft_btn.custom_minimum_size = Vector2(104, 26)
	_craft_btn.add_theme_font_size_override("font_size", 13)
	_craft_btn.add_theme_stylebox_override("normal", _box(Color("5a4020"), GOLD, 1, 3))
	_craft_btn.add_theme_stylebox_override("hover", _box(Color("6d4f28"), GOLD, 1, 3))
	_craft_btn.add_theme_stylebox_override("disabled", _box(Color("3a3327"), SLOT_BORDER, 1, 3))
	_craft_btn.add_theme_color_override("font_color", Color("f3e6c8"))
	_craft_btn.add_theme_color_override("font_disabled_color", DIM)
	_craft_btn.pressed.connect(_on_craft)
	act_row.add_child(_craft_btn)
	v.add_child(act_row)
	return wrap


## 左上：3×3 合成表 + 匹配提示。
func _build_grid_side() -> Control:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 4))
	# 2026-12-17：内容离边框留 8px，不再贴着外框。
	var pad := MarginContainer.new()
	pad.name = "GridPad"
	pad.add_theme_constant_override("margin_left", PANE_PAD)
	pad.add_theme_constant_override("margin_top", PANE_PAD)
	pad.add_theme_constant_override("margin_right", PANE_PAD)
	pad.add_theme_constant_override("margin_bottom", PANE_PAD)
	wrap.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	pad.add_child(v)

	var head := _label("— 锅 · 3×3 —", 11, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	# 居中容器包住九宫格，让合成表在方框内水平居中（对齐锻造的做法）
	var grid_wrap := CenterContainer.new()
	v.add_child(grid_wrap)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid_wrap.add_child(grid)
	for i in CraftDB.MAX_SLOTS:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(SLOT, SLOT)
		p.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 1, 3))
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(_on_slot_input.bind(i))
		var ic := TextureRect.new()
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(ic)
		grid.add_child(p)
		_slot_nodes.append({"panel": p, "icon": ic})

	# 2026-12-24：空着不显示文字；摆了材料且走自由搭配时显示预测成品与成功率。
	_rate_label = _label("", 10, GOLD)
	_rate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rate_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rate_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_rate_label)
	return wrap


## 右上：可用食材表（点一下入锅）。
func _build_mat_side() -> Control:
	var wrap := PanelContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 4))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	wrap.add_child(v)

	var head := _label("— 材料（点一下入锅）—", 11, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	# 2026-12-15 用户要求：小方框不要紧贴边框、均分整个面板宽度；材料多了靠滚轮上下翻。
	# 用四周留白的 MarginContainer 包住滚动区；滚动条隐藏（不显示白条）。
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_bottom", 6)
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(m)

	var scroll := ScrollContainer.new()
	scroll.name = "MatScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	m.add_child(scroll)
	_mat_scroll = scroll
	scroll.resized.connect(_fit_mat_cards)

	# 2026-12-16：固定小格尺寸后，用 CenterContainer 把整张网格在面板里居中，
	# 不再让格子横向撑满整块面板（用户反馈「格子太大」）。
	var grid_center := CenterContainer.new()
	grid_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid_center)

	_mat_box = GridContainer.new()
	_mat_box.columns = MAT_COLS
	_mat_box.add_theme_constant_override("h_separation", 6)
	_mat_box.add_theme_constant_override("v_separation", 6)
	grid_center.add_child(_mat_box)
	return wrap


var _mat_box: GridContainer
var _mat_scroll: ScrollContainer


## 右下：配方表（已知 cook 菜谱，点配方一键摆放）。
func _build_recipe_side() -> Control:
	var wrap := PanelContainer.new()
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 4))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	wrap.add_child(v)
	var head := _label("— 菜谱（点一下自动摆料）—", 11, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var m := MarginContainer.new()
	m.name = "RecipePad"
	m.add_theme_constant_override("margin_left", PANE_PAD)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_right", PANE_PAD)
	m.add_theme_constant_override("margin_bottom", 6)
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(m)
	var scroll := ScrollContainer.new()
	scroll.name = "RecipeScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	m.add_child(scroll)
	# 整组网格居中：格子固定尺寸，四周自然留出与面板边框的距离。
	var center := CenterContainer.new()
	center.name = "RecipeGridCenter"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	_recipe_box = GridContainer.new()
	_recipe_box.columns = RECIPE_COLS
	_recipe_box.add_theme_constant_override("h_separation", RECIPE_GAP)
	_recipe_box.add_theme_constant_override("v_separation", RECIPE_GAP)
	center.add_child(_recipe_box)
	return wrap


var _recipe_box: GridContainer


# ---------------- 刷新 ----------------
func _refresh() -> void:
	if inventory == null:
		return
	_lv_label.text = "烹饪 Lv%d" % int(levels.get("cook", 0))
	_refresh_slots()
	_refresh_materials()
	_refresh_recipes()
	_refresh_hint()


func _refresh_slots() -> void:
	for i in _slot_nodes.size():
		var d: Dictionary = _slot_nodes[i]
		var id := String(_grid[i])
		var ic: TextureRect = d["icon"]
		ic.texture = ItemDB.icon(id) if id != "" else null
		var p: PanelContainer = d["panel"]
		p.add_theme_stylebox_override("panel",
			_box(Color("241f17") if id != "" else SLOT_BG,
				Color("7a6a45") if id != "" else SLOT_BORDER, 1, 3))


## 可用食材 = 所有 cook 配方 need 里出现的 id（去重），只显示背包里有的。
func _cook_ingredients() -> Array:
	var ids := {}
	for rid0 in CraftDB.RECIPE_LIST.keys():
		var r: Dictionary = CraftDB.RECIPE_LIST[rid0]
		if String(r.get("skill", "")) != "cook":
			continue
		for nd in r.get("need", []):
			var id := String((nd as Dictionary).get("id", ""))
			if id != "":
				ids[id] = true
	var out := []
	for id in ids.keys():
		var have := int(count_of.call(id)) if count_of.is_valid() else inventory.count_of(id)
		if have > 0:
			out.append(id)
	return out


## 材料表：网格排列，至少铺满 MAT_ROWS 行，空位补暗格（参考锻造），滚动条不显示。
func _refresh_materials() -> void:
	for n in _mat_nodes:
		_mat_box.remove_child(n as Control)   # 立刻移出，避免同帧布局把旧格算进去
		(n as Control).queue_free()
	_mat_nodes.clear()
	var used := _used_counts()
	var ids: Array = []
	for id in _cook_ingredients():
		var have := int(count_of.call(id)) if count_of.is_valid() else inventory.count_of(id)
		ids.append({"id": id, "left": have - int(used.get(id, 0))})
	var rows := maxi(int(ceil(ids.size() / float(MAT_COLS))), MAT_ROWS)
	for i in rows * MAT_COLS:
		if i < ids.size():
			var d: Dictionary = ids[i]
			_mat_nodes.append(_mat_card(String(d["id"]), int(d["left"])))
		else:
			_mat_nodes.append(_mat_empty())
		_mat_box.add_child(_mat_nodes[_mat_nodes.size() - 1])
	_fit_mat_cards()
	if _mat_scroll != null and _mat_scroll.size.y <= 1.0:
		_fit_mat_cards.call_deferred()


## 2026-12-16：固定小格尺寸（60×46），整张网格由 CenterContainer 居中；
## 不再随面板宽度撑满，图标和数量在格内垂直居中。
func _fit_mat_cards() -> void:
	if _mat_nodes.is_empty():
		return
	for n in _mat_nodes:
		(n as Control).custom_minimum_size = Vector2(MAT_CARD_W, MAT_CARD_H)


## 材料空格：暗底、不可点、无图标（对齐锻造 _mat_empty 的观感）。
func _mat_empty() -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(56, 44)
	p.add_theme_stylebox_override("panel", _box(Color("151310"), Color("2b261e"), 1, 3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## 有料的材料卡：图标 + 数量，点一下入锅。
func _mat_card(id: String, left: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(56, 44)
	p.add_theme_stylebox_override("panel",
		_box(SLOT_BG if left > 0 else Color("1a1713"), SLOT_BORDER, 1, 3))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	# 2026-12-16 用户要求：hover 提示与行囊物品信息统一（自绘介绍卡，不用黑气泡 tooltip）
	if _tip != null:
		p.mouse_entered.connect(_tip.show.bind(id))
		p.mouse_exited.connect(_tip.hide)
	p.gui_input.connect(_on_mat_input.bind(id))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var ic := TextureRect.new()
	ic.texture = ItemDB.icon(id)
	ic.custom_minimum_size = Vector2(32, 26)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var num := _label("×%d" % left, 8, TEXT if left > 0 else DIM)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(num)
	return p


func _refresh_recipes() -> void:
	# 先立刻从容器摘掉旧格，避免 queue_free 尚未生效时下一刷多出格子。
	for r in _recipe_rows:
		var old := r.get("panel") as Control
		if old != null:
			if old.get_parent() == _recipe_box:
				_recipe_box.remove_child(old)
			old.queue_free()
	for ph in _recipe_placeholders:
		var old2 := ph as Control
		if old2 != null:
			if old2.get_parent() == _recipe_box:
				_recipe_box.remove_child(old2)
			old2.queue_free()
	_recipe_rows.clear()
	_recipe_placeholders.clear()
	if _tip != null:
		_tip.hide()

	var recipes: Array = []
	for rid0 in known:
		var rid := String(rid0)
		if not CraftDB.exists(rid):
			continue
		var r: Dictionary = CraftDB.RECIPE_LIST[rid]
		if String(r.get("skill", "")) != "cook":
			continue
		recipes.append(rid)

	# 2026-12-24：自由搭配记下的配法也列进菜谱（未学会的才加，点击按组合摆料、必成）。
	var rec_by_out := {}
	for rec0 in recorded:
		if not (rec0 is Dictionary):
			continue
		var rd: Dictionary = rec0
		var rout := String(rd.get("out", ""))
		var rneed0: Array = rd.get("need", []) as Array
		if rout == "" or rneed0.is_empty() or not CraftDB.exists(rout) or known.has(rout):
			continue
		if String((CraftDB.RECIPE_LIST[rout] as Dictionary).get("skill", "")) != "cook":
			continue
		if not rec_by_out.has(rout):
			rec_by_out[rout] = rneed0
			recipes.append(rout)

	for rid in recipes:
		var lv := int(levels.get("cook", 0))
		var rneed: Array = rec_by_out.get(rid, []) as Array
		var is_rec := not rneed.is_empty()
		var gate := lv < int((CraftDB.RECIPE_LIST[rid] as Dictionary).get("req_lv", 0)) \
			if is_rec else CraftDB.base_rate(rid, lv) < 0
		var p := PanelContainer.new()
		p.name = "Recipe_" + rid
		p.custom_minimum_size = Vector2(RECIPE_CELL_W, RECIPE_CELL_H)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel",
			_box(Color("1a1713") if gate else SLOT_BG, GOLD if is_rec else SLOT_BORDER, 1, 3))
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(_on_recipe_input.bind(rid, gate, rneed))
		# 2026-12-17 用户要求：图标在上、名字在下，详情仍走悬停卡。
		if _tip != null:
			var tip_txt := _recipe_tip_text(rid)
			if is_rec:
				tip_txt += "\n来源：自由搭配记下的配法（下次照摆必成）。"
			p.mouse_entered.connect(_tip.show_text.bind(tip_txt))
			p.mouse_exited.connect(_tip.hide)
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(col)
		var ic := TextureRect.new()
		ic.texture = ItemDB.icon(rid)
		ic.custom_minimum_size = Vector2(30, 30)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(ic)
		var nm := _label(ItemDB.display_name(rid) + ("（记）" if is_rec else ""),
			9, DIM if gate else (GOLD if is_rec else TEXT))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(nm)
		_recipe_box.add_child(p)
		_recipe_rows.append({"panel": p, "id": rid})

	# 补足 3×4 的空格位；空格不可点、不弹提示。
	var empty_n := maxi(0, RECIPE_SLOTS - recipes.size())
	for i in empty_n:
		var ph := PanelContainer.new()
		ph.name = "RecipeEmpty_%d" % i
		ph.custom_minimum_size = Vector2(RECIPE_CELL_W, RECIPE_CELL_H)
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ph.add_theme_stylebox_override("panel", _box(Color("15130f"), Color("3b352c"), 1, 3))
		if recipes.is_empty() and i == 0:
			var hint := _label("还没学会菜谱。\n去陈大山那儿买吧。", 9, DIM)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ph.add_child(hint)
		_recipe_box.add_child(ph)
		_recipe_placeholders.append(ph)


## 菜谱详情只在悬停时出现：材料 / 品阶 / 等级门槛。
func _recipe_tip_text(rid: String) -> String:
	var r := CraftDB.RECIPE_LIST.get(rid, {}) as Dictionary
	var tier := int(r.get("tier", 0))
	var grade := "凡品" if tier <= 0 else "良品"
	var req_lv := int(r.get("req_lv", 0))
	var lines: Array = [ItemDB.display_name(rid) + " · " + grade]
	lines.append("材料：" + CraftDB.need_text(rid, Callable(self, "_name_of")))
	if req_lv > 0:
		lines.append("要求：烹饪 Lv%d（当前 Lv%d）" % [req_lv, int(levels.get("cook", 0))])
	else:
		lines.append("要求：无")
	lines.append("点击这一格自动摆料。")
	return "\n".join(lines)


## 按方必成；自由搭配时显示预测成品与成功率并决定是否允许开火。
func _refresh_hint() -> void:
	var rid := CraftDB.match(_grid)
	if rid != "":
		var ok := CraftDB.base_rate(rid, int(levels.get("cook", 0))) >= 0
		_craft_btn.disabled = not ok or _busy
		_rate_label.text = ""
		return
	var has := false
	for e in _grid:
		if String(e) != "":
			has = true
			break
	if not has:
		_rate_label.text = ""
		_craft_btn.disabled = true
		return
	var ev := CraftDB.evaluate(_grid, recorded, levels, 0, "cook")
	if bool(ev.get("ok", false)):
		_rate_label.text = ("按记下的配法 · " if String(ev["mode"]) == "recorded" else "自由搭配 · ") + \
			"%s · 成功率 %d%%" % [ItemDB.display_name(String(ev["out"])), int(ev["rate"])]
		_rate_label.add_theme_color_override("font_color",
			GOLD if String(ev["mode"]) == "recorded" else GREEN)
		_craft_btn.disabled = _busy
	else:
		_rate_label.text = String(ev.get("gate", "这组食材搭不出成品"))
		_rate_label.add_theme_color_override("font_color", DIM)
		_craft_btn.disabled = true


# ---------------- 交互 ----------------
func _on_mat_input(event: InputEvent, id: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _busy:
		return
	var have := int(count_of.call(id)) if count_of.is_valid() else inventory.count_of(id)
	if int(_used_counts().get(id, 0)) >= have:
		set_status("「%s」都摆上了。" % ItemDB.display_name(id))
		return
	for i in _grid.size():
		if String(_grid[i]) == "":
			_grid[i] = id
			_refresh()
			return
	set_status("锅满了（9 格）。点格子里的食材收回。")


func _on_slot_input(event: InputEvent, i: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _busy or String(_grid[i]) == "":
		return
	_grid[i] = ""
	_refresh()


func _on_recipe_input(event: InputEvent, rid: String, gate: bool, need_ids: Array = []) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _busy or rid == "":
		return
	if not need_ids.is_empty():
		var counts := {}
		for e in need_ids:
			var id := String(e)
			if id != "":
				counts[id] = int(counts.get(id, 0)) + 1
		for id in counts.keys():
			if int(count_of.call(id)) < int(counts[id]):
				set_status("食材不够：凑不齐「%s」这组记下的配法。" % ItemDB.display_name(rid))
				return
		var g: Array = []
		for i in CraftDB.MAX_SLOTS:
			g.append("")
		for i in mini(need_ids.size(), CraftDB.MAX_SLOTS):
			g[i] = String(need_ids[i])
		_grid = g
		_refresh()
		set_status("已按记下的配法摆好「%s」，点「开始烹饪」（必成）。" % ItemDB.display_name(rid))
		return
	if gate:
		set_status("「%s」要烹饪 Lv%d 才能做。" % [
			ItemDB.display_name(rid), int(CraftDB.RECIPE_LIST[rid].get("req_lv", 0))])
		return
	if not CraftDB.placeable(rid, count_of):
		set_status("食材不够：%s。" % CraftDB.need_text(rid, Callable(self, "_name_of")))
		return
	_grid = CraftDB.layout_for(rid, count_of)
	_refresh()
	set_status("已按「%s」摆好，点「开始烹饪」。" % ItemDB.display_name(rid))


func _on_craft() -> void:
	if _busy:
		return
	var ev := CraftDB.evaluate(_grid, recorded, levels, 0, "cook")
	if not bool(ev.get("ok", false)):
		set_status(String(ev.get("msg", "这组食材搭不出成品。")))
		return
	_busy = true
	_craft_btn.disabled = true
	craft_requested.emit(_grid.duplicate())


func _on_clear() -> void:
	if _busy:
		return
	_clear_grid()
	_refresh()


func _clear_grid() -> void:
	_grid.clear()
	for i in CraftDB.MAX_SLOTS:
		_grid.append("")


func _used_counts() -> Dictionary:
	var used := {}
	for e in _grid:
		var id := String(e)
		if id != "":
			used[id] = int(used.get(id, 0)) + 1
	return used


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
