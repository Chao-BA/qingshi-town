extends CanvasLayer
## 锻造 / 制衣工作台界面（《锻造小游戏.md》§3 的 3×3 合成台）。
##
## 三栏：左「材料表」（背包里能当配方的材料，3 列 × 5 行铺满、空位补暗格）、
## 中 3×3 合成表 + **正下方的**工作台动画条、右「配方表」（2026-12-26 用户定：照材料表同样
## 3 列 × 5 行铺满、空位补暗方框，点配方即自动摆放）。
## 三栏宽度比例 28% / 48% / 24%（2026-12-26 用户定：右栏配方表收缩、中间工作台扩大）。
## 判定、成功率、保底全在 CraftDB 里算；扣材料/掷骰/存档由 main 做，
## 本界面只负责「摆、点、显示」—— 这样自检能不开界面直接验规则。
##
## 配方不分技能：页签只筛「配方表」，真正用哪条技能由合成表摆出来的配方决定。

signal craft_requested(grid: Array)
signal closed

const ITEM_TIP_CARD := preload("res://scripts/item_tip_card.gd")

const SLOT := 44.0
const MAT_ICON := 26.0
# 2026-12-26 用户定三栏宽度比例：左 28% / 中 48% / 右 24%（配方表收缩、中间扩大）
const COL_L_RATIO := 28.0
const COL_M_RATIO := 48.0
const COL_R_RATIO := 24.0
const SIDE_W := 120.0     # 各栏最小宽（只做下限，实际宽度按上面比例伸展）
const MID_W := 180.0      # 中间合成栏最小宽：3×3 网格 144 + 余量
# 2026-12-26 用户定：待机显示居中放大的静态工作台，锻造时才播敲击/火星短动画
const FX_H := 76.0                             # 不撑破 384 高面板的前提下尽量放大
const FX_STAGE_W := 170.0
const FX_BENCH_POS := Vector2(40.0, 0.0)
const FX_BENCH_SIZE := Vector2(90.0, 76.0)      # workbench.png 768×648 等比 ≈1.185
const RECIPE_CELL_MIN_W := 38.0                 # 右栏收窄后 3 列刚好铺满、不留大片空白
const TOAST_HOLD := 0.9   # 2026-12-16：中央提示停留（同炼丹界面）
const TOAST_FADE := 1.6   # 缓缓淡出
const MAT_COLS := 3       # 材料表列数
const MAT_ROWS := 5       # 材料表至少铺满几行（3×5 = 15 格，空位补暗格）
# 2026-12-26 用户定：配方列表布局照材料表来（同样 3×5、高度均分、空位补暗方框）
const RECIPE_COLS := MAT_COLS
const RECIPE_ROWS := MAT_ROWS
# 2026-12-17 用户要求：工作台（锻造/制衣）材料表不显示用不上的食材/水产/药材。
# 材料表按 CraftDB 材料族枚举；herb=药材、food=食材、fish=水产 三族在工作台配方里根本用不上，
# 这里只做「显示层」过滤，不动 CraftDB.FAMILY_IDS（烹饪配方/任务/自检仍按原族表）。
# 2026-12-26：捕鱼线新增 fish 族后河鱼会混进工作台材料表，补进跳过名单（鱼菜仍在烹饪界面显示）。
const MAT_SKIP_FAMILIES := ["herb", "food", "fish"]
# 2026-12-24：右栏配方列表直接用产出物自身图标（木剑用 wooden_sword.png、木制手套用 wooden_gloves.png）；
# 行囊里的「配方」道具才按细类共用配方图。

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color("14130f")
const SLOT_BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const GREEN := Color("8ce06a")
const RED := Color("c8705a")
# 体力条配色：与左上角状态牌 status_hud.gd 同一套（2026-12-16 用户要求两页顶部统一）
const STAM_TRACK := Color("2a241c")
const STAM_FILL := Color("8fae6a")

var inventory: Inventory
var count_of: Callable = Callable()     # main._count_any：认材料族
var known: Array = []                   # 已知配方 id（存档里的 known_recipes）
var levels: Dictionary = {}             # {"forge": 1, "tailor": 0}
var recorded: Array = []                # 自由搭配成功后记下的配法 [{need, out}]

var _open := false
var _tab := "forge"
var _grid: Array = []
var _mat_cards: Array = []              # {"panel","icon","num","id"}
var _slot_nodes: Array = []             # [{"panel","icon","id"}]
var _recipe_rows: Array = []            # [{"panel","name","need","gate","id"}]
var _recipe_empties: Array = []         # 配方表补足 3×5 的暗框格子

var _title: Label
var _lv_label: Label
var _stam_bar: ProgressBar
var _stam_val: Label
var _rate_label: Label
var _craft_btn: Button
var _tab_btns: Dictionary = {}
var _tip: Node                         # 材料格悬停介绍卡（item_tip_card）
var _mat_box: GridContainer
var _mat_scroll: ScrollContainer
var _recipe_box: GridContainer
var _recipe_scroll: ScrollContainer
var _fx_panel: PanelContainer
var _bench: TextureRect
var _hammer: Control
var _flash: ColorRect                   # 落锤瞬间的火星亮光
var _sparks: Array = []                 # 火星粒子
var _fx_tween: Tween
var _bench_tween: Tween
const SPARK_ORIGIN := Vector2(85.0, 34.0)
# 2026-12-16：所有操作反馈走屏幕中央 toast，框内只留工作台图 + 锤子/火花动画。
var _toast_layer: CanvasLayer
var _toast_box: VBoxContainer
var _toasts: Array = []
var _busy := false


func _ready() -> void:
	visible = false
	for i in CraftDB.MAX_SLOTS:
		_grid.append("")
	_build_ui()


func is_open() -> bool:
	return _open


## skill：打开时落在哪个页签（forge / tailor），空串 = 锻造
func open(inv: Inventory, known_list: Array, recorded_list: Array, level_map: Dictionary,
		cf: Callable, skill: String = "") -> void:
	inventory = inv
	if cf.is_valid():
		count_of = cf
	known = known_list.duplicate()
	recorded = recorded_list.duplicate(true)
	levels = level_map.duplicate()
	_tab = skill if skill != "" else "forge"
	_clear_grid()
	_reset_fx()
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


## main 结算后同步：学会的配方 / 记下的自由配法 / 技能等级都可能变了。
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
		_tip.hide()    # 鼠标没发 mouse_exited 就关界面时，手动收掉介绍卡
	closed.emit()


## 2026-12-16：操作反馈走屏幕中央悬浮提示，慢慢淡出，不再占中栏固定行。
func set_status(msg: String) -> void:
	if msg != "":
		_show_toast(msg, GOLD)


## 合成结果由 main 回灌：结果也走中央悬浮提示，框内只播锤子/火花动画。
func show_result(ok: bool, msg: String) -> void:
	if msg != "":
		_show_toast(msg, GREEN if ok else RED)
	# 无论成不成，材料都已经在 main 那边扣掉了 —— 九宫格必须清空，
	# 否则格子里还摆着已经花掉的料，再点一次就是"账上没料、界面还有料"。
	_clear_grid()
	_play_fx(ok)
	_busy = false


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "CraftRoot"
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
	panel.name = "CraftPanel"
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
	col.add_child(_build_tabs())
	var body := HBoxContainer.new()
	body.name = "CraftBody"
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	body.add_child(_build_materials())
	body.add_child(_build_grid_side())
	body.add_child(_build_recipes())
	col.add_child(_build_bottom())

	# 材料格悬停介绍卡：挂在 root 最上层，z_index=100 盖住面板，绝不吞鼠标。
	_tip = ITEM_TIP_CARD.new()
	_tip.name = "ItemTipCard"
	root.add_child(_tip)
	_build_toast_layer()


## 中央提示独立一层，盖在工作台面板（layer=20）之上；整层不吃鼠标。
func _build_toast_layer() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "CraftToastLayer"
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
	_toast_box.name = "CraftToasts"
	_toast_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_toast_box.add_theme_constant_override("separation", 10)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_toast_box)


func _show_toast(msg: String, color: Color) -> void:
	if _toast_box == null or msg == "":
		return
	# 同一句话连发就重开淡出，不叠一摞相同的字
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
	lb.name = "CraftToast"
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


func _build_top() -> Control:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)

	_title = _label("工作台", 13, GOLD)
	top.add_child(_title)

	_lv_label = _label("", 11, DIM)
	top.add_child(_lv_label)

	# 2026-12-16 用户要求：体力条放顶栏，与左上角状态牌同一画风。
	top.add_child(_build_stamina_bar())

	# 2026-12-23：把 × 顶到面板最右上角（与行囊顶栏一致）
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)

	var close_btn := Button.new()
	close_btn.name = "CraftClose"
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


## 顶栏体力条：[体力] [ProgressBar] [当前/上限]。配色/高度照 status_hud 的体力行。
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


func _build_tabs() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	for pair in [["forge", "锻造"], ["tailor", "制衣"]]:
		var sk := String(pair[0])
		var b := Button.new()
		b.name = "CraftTab_" + sk
		b.text = String(pair[1])
		b.custom_minimum_size = Vector2(76, 24)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", TEXT)
		b.pressed.connect(_on_tab.bind(sk))
		row.add_child(b)
		_tab_btns[sk] = b

	_rate_label = _label("", 11, GOLD)
	_rate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rate_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_rate_label)
	return row


func _build_materials() -> Control:
	var box := PanelContainer.new()
	box.name = "MatSide"
	box.custom_minimum_size = Vector2(SIDE_W, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = COL_L_RATIO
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

	var head := _label("— 材料 · 背包里的料 —", 11, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.name = "MatScroll"
	scroll.custom_minimum_size = Vector2(0, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)
	_mat_scroll = scroll
	# 面板尺寸一变（窗口缩放 / 换分辨率）就重算卡片高度，让 5 行始终铺满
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
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = COL_M_RATIO
	v.add_theme_constant_override("separation", 4)

	# 2026-12-14 用户要求：删掉「合成表 3×3」标题行。
	var wrap := CenterContainer.new()
	var g := GridContainer.new()
	g.name = "CraftGrid"
	g.columns = 3
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	wrap.add_child(g)
	v.add_child(wrap)

	for i in CraftDB.MAX_SLOTS:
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

	# 2026-12-16 用户要求：状态反馈改成屏幕中央悬浮淡出提示，中栏不再留固定文字行；
	# 腾出的高度给动画条，按钮行仍与左右两栏底部齐平。

	# 锻造台（动画条）挂在中栏，紧贴合成表正下方 —— 2026-12-10 用户要求，
	# 不再横跨整个面板、也不占两侧表格下方的位置。
	# 2026-12-14：改为 EXPAND_FILL，自动撑高直到按钮行与左右两栏底部齐平。
	v.add_child(_build_fx())

	# 2026-12-14 用户要求：删掉「一键摆放」按钮（点配方即自动摆放）；
	# 清空与开工放同一行，清空按钮做小一点。
	var act_row := HBoxContainer.new()
	act_row.alignment = BoxContainer.ALIGNMENT_CENTER
	act_row.add_theme_constant_override("separation", 8)

	var clear_btn := Button.new()
	clear_btn.name = "CraftClear"
	clear_btn.text = "清空"
	clear_btn.custom_minimum_size = Vector2(48, 24)
	clear_btn.add_theme_font_size_override("font_size", 10)
	clear_btn.add_theme_stylebox_override("normal", _box(Color("3a3327"), SLOT_BORDER, 1, 3))
	clear_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	clear_btn.add_theme_color_override("font_color", TEXT)
	clear_btn.pressed.connect(_on_clear)
	act_row.add_child(clear_btn)

	_craft_btn = Button.new()
	_craft_btn.name = "CraftGo"
	_craft_btn.text = "锻造"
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
	# 按钮行固定在动画条正下方（动画条 EXPAND_FILL 撑开后自然贴到中栏底部）。
	return v


func _build_recipes() -> Control:
	var box := PanelContainer.new()
	box.name = "RecipeSide"
	box.custom_minimum_size = Vector2(SIDE_W, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = COL_R_RATIO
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

	var head := _label("— 配方 · 会的都在这儿 —", 11, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.name = "RecipeScroll"
	scroll.custom_minimum_size = Vector2(0, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)
	_recipe_scroll = scroll
	# 与材料表一致：面板尺寸一变就重算格子高度，5 行始终铺满
	scroll.resized.connect(_fit_recipe_cards)

	# 2026-12-26 用户定：配方列表照材料表铺格（3 列 × 至少 5 行、空位补暗框、撑满栏宽）
	_recipe_box = GridContainer.new()
	_recipe_box.name = "RecipeList"
	_recipe_box.columns = RECIPE_COLS
	_recipe_box.add_theme_constant_override("h_separation", 5)
	_recipe_box.add_theme_constant_override("v_separation", 5)
	scroll.add_child(_recipe_box)
	return box


## 工作台展示区（2026-12-26 用户定）：待机只显示居中放大的静态工作台画面，
## 点「锻造 / 制衣」时播放三次锤击 + 多颗火星迸溅 + 工作台轻微震动，结束后回归静态。
## 纯装饰，不参与判定；框内不留文字，结果只走中央悬浮提示。
func _build_fx() -> Control:
	_fx_panel = PanelContainer.new()
	_fx_panel.name = "CraftFx"
	_fx_panel.custom_minimum_size = Vector2(MID_W, FX_H)
	_fx_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL   # 撑满中栏剩余高度，顶按钮到底
	_fx_panel.add_theme_stylebox_override("panel", _box(Color("0f0e0b"), SLOT_BORDER, 1, 3))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_panel.add_child(center)

	var stage := Control.new()
	stage.name = "FxStage"
	stage.custom_minimum_size = Vector2(FX_STAGE_W, FX_H)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(stage)

	_bench = TextureRect.new()
	_bench.name = "Bench"
	_bench.texture = load("res://assets/workbench.png") as Texture2D
	_bench.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bench.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bench.position = FX_BENCH_POS
	_bench.size = FX_BENCH_SIZE
	_bench.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_bench)

	# 铁锤：木柄 + 铁头；待机隐藏，敲击时才出现
	_hammer = Control.new()
	_hammer.name = "Hammer"
	_hammer.position = Vector2(112, 2)
	_hammer.pivot_offset = Vector2(2, 34)
	_hammer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hammer.visible = false
	var handle := ColorRect.new()
	handle.color = Color("8a6540")
	handle.position = Vector2(0, 10)
	handle.size = Vector2(4, 26)
	handle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hammer.add_child(handle)
	var head := ColorRect.new()
	head.color = Color("b8b3a6")
	head.position = Vector2(-6, 2)
	head.size = Vector2(16, 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hammer.add_child(head)
	stage.add_child(_hammer)

	_flash = ColorRect.new()
	_flash.name = "ImpactFlash"
	_flash.position = SPARK_ORIGIN - Vector2(9, 9)
	_flash.size = Vector2(18, 18)
	_flash.color = Color(1, 0.92, 0.62, 0.85)
	_flash.pivot_offset = Vector2(9, 9)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false
	stage.add_child(_flash)

	# 8 颗火星，敲击瞬间从台面迸出并渐隐
	for i in 8:
		var sp := ColorRect.new()
		sp.name = "Spark_%d" % i
		sp.size = Vector2(5, 5)
		sp.color = Color(1, 0.86, 0.42) if i % 2 == 0 else Color(1, 0.96, 0.72)
		sp.position = SPARK_ORIGIN
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp.visible = false
		stage.add_child(sp)
		_sparks.append(sp)
	return _fx_panel


func _build_bottom() -> Control:
	# 开工按钮已移到中栏「清空 / 开工」同一行，这里只留一行规则提示。
	var tip := _label("体力 30；按方连败 2 次必成，或放 2~4 种料自由搭配记方。", 10, DIM)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.clip_text = true   # 中文长句不折行时别把整块面板撑宽
	return tip


# ---------------- 刷新 ----------------
func _refresh() -> void:
	if inventory == null:
		return
	var forge_lv := int(levels.get("forge", 0))
	var tailor_lv := int(levels.get("tailor", 0))
	_lv_label.text = "锻造 Lv%d　·　制衣 Lv%d" % [forge_lv, tailor_lv]
	_title.text = "工作台 · " + ("锻造台" if _tab == "forge" else "制衣台")
	for sk in _tab_btns.keys():
		var b: Button = _tab_btns[sk]
		var on := String(sk) == _tab
		b.add_theme_stylebox_override("normal",
			_box(Color("5a4020") if on else Color("2a251d"), GOLD if on else SLOT_BORDER, 1, 3))
	_refresh_materials()
	_refresh_slots()
	_refresh_recipes()
	_refresh_rate()


## 体力由 main 通过 count_of 之外的接口拿不到，界面只显示次数提示；
## 这里用 0 表示「不显示具体值」——main 每次 open/刷新时会把真值写进 _stamina_hint。
var _stamina_hint := ""


func _stamina_cur() -> int:
	return _stamina_val


var _stamina_val := 0


func set_stamina(cur: int, max_v: int) -> void:
	_stamina_val = cur
	_stamina_hint = "%d/%d" % [cur, max_v]
	if _stam_bar != null:
		var mx := maxi(1, max_v)
		_stam_bar.max_value = mx
		_stam_bar.value = clampf(cur, 0, mx)
	if _stam_val != null:
		_stam_val.text = _stamina_hint


func _refresh_materials() -> void:
	for c in _mat_cards:
		var old := (c["panel"] as Control)
		_mat_box.remove_child(old)     # 立刻移出，否则同一帧布局会把旧格子也算进去
		old.queue_free()
	_mat_cards.clear()
	var used := _used_counts()
	var ids: Array = []
	for fam in CraftDB.FAMILY_IDS.keys():
		if MAT_SKIP_FAMILIES.has(String(fam)):
			continue   # 食材/药材等用不上的族不进工作台材料表（2026-12-17 用户要求）
		for id0 in CraftDB.ids_in(String(fam)):
			var id := String(id0)
			var have := int(count_of.call(id)) if count_of.is_valid() else inventory.count_of(id)
			if have <= 0:
				continue
			ids.append({"id": id, "left": have - int(used.get(id, 0)), "fam": String(fam)})
	# 至少铺满 MAT_ROWS 行（3 × 5 = 15 格），空位补暗格 —— 材料少时不再留一大片空白；
	# 材料超过 15 种就多出整行、靠滚轮翻（滚动条不显示，免得挤掉卡片宽度）。
	var rows := maxi(int(ceil(ids.size() / float(MAT_COLS))), MAT_ROWS)
	for i in rows * MAT_COLS:
		var card: Dictionary
		if i < ids.size():
			var d: Dictionary = ids[i]
			card = _mat_card(String(d["id"]), int(d["left"]), String(d["fam"]))
		else:
			card = _mat_empty()
		_mat_box.add_child(card["panel"])
		_mat_cards.append(card)
	_fit_mat_cards()
	if _mat_scroll != null and _mat_scroll.size.y <= 1.0:
		_fit_mat_cards.call_deferred()


## 卡片高度按滚动区可用高度均分，5 行正好铺满（窗口缩放后自动跟）。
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


## 材料不够 15 件时补的空格：暗底、不可点、无图标。
func _mat_empty() -> Dictionary:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(46, 45)
	p.add_theme_stylebox_override("panel", _box(Color("151310"), Color("2b261e"), 1, 3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return {"panel": p, "icon": null, "num": null, "id": ""}


func _mat_card(id: String, left: int, fam: String) -> Dictionary:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(46, 45)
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
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)

	var ic := TextureRect.new()
	ic.texture = ItemDB.icon(id)
	ic.custom_minimum_size = Vector2(0, MAT_ICON)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)

	var num := _label("×%d" % left, 9, TEXT if left > 0 else DIM)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	for ph in _recipe_empties:
		var old2 := ph as Control
		if old2 != null:
			if old2.get_parent() == _recipe_box:
				_recipe_box.remove_child(old2)
			old2.queue_free()
	_recipe_empties.clear()
	if _tip != null:
		_tip.hide()
	var any := false
	for rid0 in known:
		var rid := String(rid0)
		if not CraftDB.exists(rid):
			continue
		var r: Dictionary = CraftDB.RECIPE_LIST[rid]
		if String(r.get("skill", "")) != _tab:
			continue
		any = true
		var lv := int(levels.get(_tab, 0))
		var gate := CraftDB.base_rate(rid, lv) < 0
		var p := PanelContainer.new()
		p.name = "Recipe_" + rid
		p.custom_minimum_size = Vector2(RECIPE_CELL_MIN_W, 45)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel",
			_box(Color("1a1713") if gate else SLOT_BG, SLOT_BORDER, 1, 3))
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(_on_recipe_input.bind(rid, gate, []))
		# 2026-12-17 用户要求：格子只留图标+名字，材料/等级走悬停卡。
		if _tip != null:
			p.mouse_entered.connect(_tip.show_text.bind(_recipe_tip_text(rid, gate)))
			p.mouse_exited.connect(_tip.hide)
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(col)

		# 2026-12-24 用户定：配方列表用产出物自身图标（木剑→wooden_sword.png）。
		var out_id := String(r.get("out", rid))
		var ic := TextureRect.new()
		ic.texture = ItemDB.icon(out_id)
		ic.custom_minimum_size = Vector2(0, MAT_ICON)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(ic)

		var nm := _label(ItemDB.display_name(out_id), 9, DIM if gate else TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(nm)
		_recipe_box.add_child(p)
		_recipe_rows.append({"panel": p, "name": nm,
			"need": CraftDB.need_text(rid, Callable(self, "_name_of")), "id": rid})

	# 自由搭配成功后记下的配法：同细类/同产出归到对应页签，点击自动摆料、下次必成。
	for rec0 in recorded:
		if not (rec0 is Dictionary):
			continue
		var rec: Dictionary = rec0
		var rout := String(rec.get("out", ""))
		if not CraftDB.exists(rout) or known.has(rout):
			continue
		var rr: Dictionary = CraftDB.RECIPE_LIST[rout]
		if String(rr.get("skill", "")) != _tab:
			continue
		var rneed: Array = rec.get("need", []) as Array
		if rneed.is_empty():
			continue
		any = true
		var rgate := CraftDB.base_rate(rout, int(levels.get(_tab, 0))) < 0
		var rp := PanelContainer.new()
		rp.name = "Record_" + rout
		rp.custom_minimum_size = Vector2(RECIPE_CELL_MIN_W, 45)
		rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		rp.add_theme_stylebox_override("panel",
			_box(Color("1a1713") if rgate else SLOT_BG, GOLD, 1, 3))
		rp.mouse_filter = Control.MOUSE_FILTER_STOP
		rp.gui_input.connect(_on_recipe_input.bind(rout, rgate, rneed))
		if _tip != null:
			rp.mouse_entered.connect(_tip.show_text.bind(
				"「%s（记）」\n来源：自由搭配记下的配法，照着摆必成。\n材料：" % ItemDB.display_name(rout)
				+ CraftDB.need_text(rout, Callable(self, "_name_of")) + "\n点击这一格自动摆料。"))
			rp.mouse_exited.connect(_tip.hide)
		var rcol := VBoxContainer.new()
		rcol.alignment = BoxContainer.ALIGNMENT_CENTER
		rcol.add_theme_constant_override("separation", 2)
		rcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rp.add_child(rcol)
		var ric := TextureRect.new()
		ric.texture = ItemDB.icon(String(rr.get("out", rout)))
		ric.custom_minimum_size = Vector2(0, MAT_ICON)
		ric.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ric.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rcol.add_child(ric)
		var rnm := _label(ItemDB.display_name(rout) + "（记）", 9, DIM if rgate else GOLD)
		rnm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rnm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rnm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rcol.add_child(rnm)
		_recipe_box.add_child(rp)
		_recipe_rows.append({"panel": rp, "name": rnm,
			"need": CraftDB.need_text(rout, Callable(self, "_name_of")), "id": rout})

	# 至少铺满 RECIPE_ROWS 行（3×5 = 15 格），空位补暗方框 —— 与材料表完全同款；
	# 配方超过 15 种就多出整行、靠滚轮翻（滚动条隐藏，免得挤掉格子宽度）。
	var rows := maxi(int(ceil(_recipe_rows.size() / float(RECIPE_COLS))), RECIPE_ROWS)
	var empty_n := rows * RECIPE_COLS - _recipe_rows.size()
	for i in empty_n:
		var ph := _recipe_empty(not any and i == 0)
		_recipe_box.add_child(ph)
		_recipe_empties.append(ph)
	_fit_recipe_cards()
	if _recipe_scroll != null and _recipe_scroll.size.y <= 1.0:
		_fit_recipe_cards.call_deferred()


## 配方格与材料格等高：按滚动区可用高度均分，5 行正好铺满（窗口缩放后自动跟）。
func _fit_recipe_cards() -> void:
	if _recipe_scroll == null:
		return
	var h := _recipe_scroll.size.y
	if h <= 1.0 or (_recipe_rows.is_empty() and _recipe_empties.is_empty()):
		return
	var sep := 5.0
	var ch := (h - (RECIPE_ROWS - 1) * sep) / float(RECIPE_ROWS)
	ch = clampf(ch, 40.0, 72.0)
	for r in _recipe_rows:
		(r["panel"] as Control).custom_minimum_size.y = ch
	for ph in _recipe_empties:
		(ph as Control).custom_minimum_size.y = ch


## 配方不够 15 件时补的暗框：与材料表 _mat_empty 同色、不可点、无图标。
func _recipe_empty(with_hint: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "RecipeEmpty_%d" % _recipe_empties.size()
	p.custom_minimum_size = Vector2(RECIPE_CELL_MIN_W, 45)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", _box(Color("151310"), Color("2b261e"), 1, 3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if with_hint:
		var hint := _label("暂无配方", 9, DIM)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(hint)
	return p


## 配方详情只在悬停时出现：材料 / 品阶 / 等级要求（2026-12-17 用户要求）。
func _recipe_tip_text(rid: String, gate: bool) -> String:
	var r: Dictionary = CraftDB.RECIPE_LIST.get(rid, {})
	var tier := int(r.get("tier", 0))
	var grade := "凡品" if tier <= 0 else "良品"
	var out_id := String(r.get("out", rid))
	var lines: Array = [ItemDB.display_name(out_id) + " · " + grade]
	lines.append("材料：" + CraftDB.need_text(rid, Callable(self, "_name_of")))
	var req_lv := int(r.get("req_lv", 0))
	if req_lv > 0:
		lines.append("要求：%s Lv%d（当前 Lv%d）" % [_tab, req_lv, int(levels.get(_tab, 0))])
	else:
		lines.append("要求：无")
	lines.append("点击这一格自动摆料。")
	if gate:
		lines.append("等级不足，眼下做不了。")
	return "\n".join(lines)


func _refresh_rate() -> void:
	var rid := CraftDB.match(_grid)
	var skill := _tab
	if rid != "":
		skill = String(CraftDB.RECIPE_LIST[rid].get("skill", _tab))
	# 按钮文字跟随页签：锻造页叫「锻造」、制衣页叫「制衣」。
	# 不再出现「缝制」——切到制衣页时用户会以为那个按钮不见了（2026-12-10 用户定）。
	_craft_btn.text = "锻造" if _tab == "forge" else "制衣"
	if rid == "":
		if not _grid_has_item():
			_rate_label.text = "空着"
			_rate_label.add_theme_color_override("font_color", DIM)
			_craft_btn.disabled = true
			return
		# 2026-12-24：不精确匹配时走自由搭配 / 记下的配法（参考炼丹）。
		var ev := CraftDB.evaluate(_grid, recorded, levels, 0, _tab)
		if bool(ev.get("ok", false)):
			var txt2 := ("按记下的配法 · " if String(ev["mode"]) == "recorded" else "自由搭配 · ") + \
				"%s · 成功率 %d%%" % [ItemDB.display_name(String(ev["out"])), int(ev["rate"])]
			_rate_label.text = txt2
			_rate_label.add_theme_color_override("font_color",
				GOLD if String(ev["mode"]) == "recorded" else GREEN)
			_craft_btn.disabled = _busy
		else:
			_rate_label.text = String(ev.get("gate", "这组材料搭不出成品"))
			_rate_label.add_theme_color_override("font_color", DIM)
			_craft_btn.disabled = true
		return
	var lv := int(levels.get(skill, 0))
	var st := int(_streak_of().get(rid, 0))
	var rt := CraftDB.rate(rid, lv, _grid, st)
	if rt < 0:
		_rate_label.text = "%s：等级不够（需 Lv%d）" % [
			ItemDB.display_name(rid), int(CraftDB.RECIPE_LIST[rid].get("req_lv", 0))]
		_rate_label.add_theme_color_override("font_color", RED)
		_craft_btn.disabled = true
		return
	var txt := "%s　成功率 %d%%" % [ItemDB.display_name(rid), rt]
	if rt >= 100:
		txt += "（保底必成）"
	_rate_label.text = txt
	_rate_label.add_theme_color_override("font_color", GREEN)
	_craft_btn.disabled = _busy


var _fail_streak: Dictionary = {}


func _streak_of() -> Dictionary:
	return _fail_streak


func set_fail_streak(d: Dictionary) -> void:
	_fail_streak = d.duplicate()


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
	set_status("九宫格满了（最多 9 格）。先点格子里的材料收回。")
	_refresh()


func _on_slot_input(event: InputEvent, i: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _busy:
		return
	if String(_grid[i]) == "":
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
				set_status("材料不够：凑不齐「%s」这组记下的配法。" % ItemDB.display_name(rid))
				return
		var grid2: Array = []
		for i in CraftDB.MAX_SLOTS:
			grid2.append("")
		for i in mini(need_ids.size(), CraftDB.MAX_SLOTS):
			grid2[i] = String(need_ids[i])
		_grid = grid2
		_refresh()
		set_status("已按记下的配法摆好「%s」，点下方按钮开工（必成）。" % ItemDB.display_name(rid))
		return
	if gate:
		set_status("「%s」要 Lv%d 才能造。" % [
			ItemDB.display_name(rid), int(CraftDB.RECIPE_LIST[rid].get("req_lv", 0))])
		return
	if not CraftDB.placeable(rid, count_of):
		set_status("材料不够：%s。" % CraftDB.need_text(rid, Callable(self, "_name_of")))
		return
	_grid = CraftDB.layout_for(rid, count_of)
	_refresh()
	set_status("已按「%s」摆好，点下方按钮开工。" % ItemDB.display_name(rid))


## 仅给 main.gd 的 --craft-fill 截图参数用；界面上已无「一键摆放」按钮，
## 玩家侧只能点配方触发自动摆放。
func _on_auto_place() -> void:
	var rid := CraftDB.match(_grid)
	if rid == "":
		for rid0 in known:
			var r := String(rid0)
			if CraftDB.exists(r) and String(CraftDB.RECIPE_LIST[r].get("skill", "")) == _tab \
					and CraftDB.base_rate(r, int(levels.get(_tab, 0))) >= 0 \
					and CraftDB.placeable(r, count_of):
				rid = r
				break
	if rid == "":
		set_status("这一页的配方都凑不齐材料。")
		return
	_grid = CraftDB.layout_for(rid, count_of)
	_refresh()
	set_status("已按「%s」摆好。" % ItemDB.display_name(rid))


func _on_clear() -> void:
	if _busy:
		return
	_clear_grid()
	_refresh()


func _clear_grid() -> void:
	_grid.clear()
	for i in CraftDB.MAX_SLOTS:
		_grid.append("")


func _on_tab(sk: String) -> void:
	if _busy:
		return
	_tab = sk
	_refresh()


func _on_craft() -> void:
	if _busy:
		return
	var ev := CraftDB.evaluate(_grid, recorded, levels,
		int(_streak_of().get(CraftDB.match(_grid), 0)), _tab)
	if not bool(ev.get("ok", false)):
		set_status(String(ev.get("msg", "摆的东西搭不出成品。")))
		return
	_busy = true
	_craft_btn.disabled = true
	craft_requested.emit(_grid.duplicate())


func _play_fx(_ok: bool) -> void:
	if _hammer == null:
		return
	# 成败文字走中央 toast（show_result），框内播三次敲击 + 火星 + 轻微震动。
	if _fx_tween != null and _fx_tween.is_running():
		_fx_tween.kill()
	_reset_fx()
	_hammer.visible = true
	var tw := create_tween()
	_fx_tween = tw
	for i in 3:
		tw.tween_property(_hammer, "rotation", deg_to_rad(-52.0), 0.08)
		tw.tween_property(_hammer, "rotation", deg_to_rad(26.0), 0.07)
		tw.tween_callback(_fx_strike.bind(i))
		tw.tween_property(_hammer, "rotation", deg_to_rad(-32.0), 0.10)
	tw.tween_callback(_fx_done)


## 一次落锤：工作台抖动 + 8 颗火星向四周迸出渐隐
func _fx_strike(_i: int) -> void:
	if _bench != null:
		if _bench_tween != null and _bench_tween.is_running():
			_bench_tween.kill()
		_bench_tween = create_tween()
		_bench_tween.tween_property(_bench, "position", FX_BENCH_POS + Vector2(0, 2), 0.03)
		_bench_tween.tween_property(_bench, "position", FX_BENCH_POS + Vector2(-2, -1), 0.04)
		_bench_tween.tween_property(_bench, "position", FX_BENCH_POS, 0.06)
	if _flash != null:
		_flash.visible = true
		_flash.modulate.a = 1.0
		_flash.scale = Vector2(0.5, 0.5)
		var ft := create_tween()
		ft.tween_property(_flash, "scale", Vector2(1.6, 1.6), 0.14)
		ft.parallel().tween_property(_flash, "modulate:a", 0.0, 0.14)
		ft.tween_callback(_hide_flash)
	var n := _sparks.size()
	for si in n:
		var sp := _sparks[si] as ColorRect
		var ang := -PI * 0.88 + (PI * 0.76) * (float(si) / maxf(1.0, float(n - 1)))
		var dist := 14.0 + float(si % 3) * 9.0
		sp.position = SPARK_ORIGIN
		sp.modulate.a = 1.0
		sp.visible = true
		var pt := create_tween()
		pt.tween_property(sp, "position", SPARK_ORIGIN + Vector2(cos(ang), sin(ang)) * dist, 0.26)
		pt.parallel().tween_property(sp, "modulate:a", 0.0, 0.26)
		pt.tween_callback(_hide_spark.bind(sp))


func _hide_spark(sp: ColorRect) -> void:
	sp.visible = false


func _hide_flash() -> void:
	_flash.visible = false


## 回到待机：只留静态工作台画面，锤子/火星全部收起
func _reset_fx() -> void:
	if _hammer != null:
		_hammer.rotation = 0.0
		_hammer.visible = false
	if _bench != null:
		_bench.position = FX_BENCH_POS
	if _flash != null:
		_flash.visible = false
	for sp in _sparks:
		(sp as ColorRect).visible = false


func _fx_done() -> void:
	_reset_fx()
	_busy = false
	_craft_btn.disabled = CraftDB.match(_grid) == ""
	_refresh()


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
