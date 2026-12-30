extends CanvasLayer
## 家园仓库界面（自家屋储物箱）：左右双栏「行囊 / 仓库」，同分类分页。
## 点左栏一件 → 整组存入；点右栏一件 → 整组取出；下方按钮可整类存取。
## 风格与格子规格沿用 inventory_ui / codex_ui：深木底 + 金边 + 38px 格 / 32px 整数倍图标。

signal closed

const ITEM_TIP_CARD := preload("res://scripts/item_tip_card.gd")

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color(0.078, 0.075, 0.059, 0.62)
const ROW_BG := Color("14130f")
const BORDER := Color("4b4438")
const SEL_BORDER := Color("d8bb78")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

const SLOT_SIZE := 38.0
const ICON_SIZE := 32.0
const SLOT_OUTER := SLOT_SIZE + 2.0
const GRID_COLS := 6
const GRID_W := GRID_COLS * SLOT_OUTER + (GRID_COLS - 1) * 4
const HIDDEN_IN_BAG := ["copper_coin", "spirit_stone"]

const PANEL_W := 620.0
const PANEL_H := 358.0

var inventory: Inventory
var storage: Inventory
var toast_callback: Callable

var _open := false
var _cat := "equip"
var _root: Control
var _panels: Dictionary = {}     # "bag" / "storage" -> {"grid", "slots", "count_lb", "cat_btns"}
var _status_lb: Label
var _tip: Node                   # 物品悬停介绍卡（与行囊/工作台/炼丹同一张）


func _ready() -> void:
	layer = 20                    # 与行囊/图鉴同层，打开时由 main 互斥关闭其它面板
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func category() -> String:
	return _cat


func open(inv: Inventory, sto: Inventory, toast_cb: Callable = Callable()) -> void:
	inventory = inv
	storage = sto
	toast_callback = toast_cb
	_open = true
	visible = true
	_cat = "equip"
	refresh()


func close() -> void:
	if not _open:
		return
	if _tip != null:
		_tip.hide()
	_open = false
	visible = false
	closed.emit()


func refresh() -> void:
	if not _open or _root == null:
		return
	if _tip != null:
		_tip.hide()
	for side in ["bag", "storage"]:
		_refresh_side(side)
	_update_status()


## 自检用：返回某侧当前分类下可见的物品 id（按格子顺序，空槽跳过）
func shown_ids(side: String) -> Array:
	var out: Array = []
	var d: Dictionary = _panels.get(side, {})
	var inv: Inventory = inventory if side == "bag" else storage
	if inv == null or not d.has("slots"):
		return out
	var rng := inv.cat_range(_cat)
	var slots: Array = d["slots"]
	for i in slots.size():
		var gidx := rng.x + i
		if gidx >= inv.slots.size():
			break
		var item: Dictionary = inv.slots[gidx]
		if not item.is_empty():
			var id := String(item["id"])
			if not HIDDEN_IN_BAG.has(id):
				out.append(id)
	return out


## 自检用：按物品 id 或可见格序号点一下（side = "bag" / "storage"）
func debug_click(side: String, key) -> void:
	if key is String:
		var inv: Inventory = inventory if side == "bag" else storage
		if inv == null:
			return
		var rng := inv.cat_range(_cat)
		for i in inv.cat_cap:
			var gidx := rng.x + i
			if gidx >= inv.slots.size():
				break
			var item: Dictionary = inv.slots[gidx]
			if not item.is_empty() and String(item["id"]) == String(key):
				_on_slot_clicked(side, i)
				return
		return
	if key is int:
		_on_slot_clicked(side, int(key))


func set_category(cat: String) -> void:
	if not ItemMeta.CATEGORIES.any(func(c): return String(c["id"]) == cat):
		return
	_cat = cat
	refresh()


# ---------------- 构建 ----------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.42)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close()
	)
	_root.add_child(dim)

	var box := PanelContainer.new()
	box.name = "StoragePanel"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -PANEL_W * 0.5
	box.offset_right = PANEL_W * 0.5
	box.offset_top = -PANEL_H * 0.5
	box.offset_bottom = PANEL_H * 0.5
	box.add_theme_stylebox_override("panel", _box(BG, SEL_BORDER, 2, 4))
	_root.add_child(box)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_bottom", 10)
	box.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)

	# 标题行
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := _label("储物箱 · 存取", 16, GOLD)
	head.add_child(title)
	_status_lb = _label("点物品整组存取", 10, DIM)
	_status_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_status_lb)
	var close_btn := Button.new()
	close_btn.name = "StorageClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	# 两栏
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	for side in ["bag", "storage"]:
		cols.add_child(_build_column(side))

	# 2026-12-24：仓库左右两栏物品格悬停介绍，复用行囊/工作台/炼丹同一张卡
	_tip = ITEM_TIP_CARD.new()
	_tip.name = "ItemTipCard"
	_root.add_child(_tip)


func _build_column(side: String) -> Control:
	var col := PanelContainer.new()
	col.name = "Col_" + side
	col.custom_minimum_size = Vector2(GRID_W + 24, 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	col.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	m.add_child(v)

	var head := HBoxContainer.new()
	var title := _label("行囊" if side == "bag" else "仓库", 13, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var cnt := _label("", 11, DIM)
	head.add_child(cnt)
	v.add_child(head)

	var cat_box := HBoxContainer.new()
	cat_box.add_theme_constant_override("separation", 3)
	var cat_btns: Array = []
	for c in ItemMeta.CATEGORIES:
		var b := Button.new()
		b.text = String(c["label"])
		b.custom_minimum_size = Vector2(40, 24)
		b.add_theme_font_size_override("font_size", 10)
		b.pressed.connect(set_category.bind(String(c["id"])))
		cat_box.add_child(b)
		cat_btns.append({"id": String(c["id"]), "button": b})
	v.add_child(cat_box)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(GRID_W + 8, 220)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "Grid_" + side
	grid.columns = GRID_COLS
	grid.custom_minimum_size = Vector2(GRID_W, 0)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)

	var slots: Array = []
	for i in 30:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		panel.add_theme_stylebox_override("panel", _box(SLOT_BG, BORDER, 1, 2))
		panel.gui_input.connect(_on_slot_gui.bind(side, i))
		panel.mouse_entered.connect(_on_slot_hover.bind(side, i))
		panel.mouse_exited.connect(_on_slot_hover_exit)
		var body := Control.new()
		body.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(body)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = (Vector2(SLOT_SIZE, SLOT_SIZE) - Vector2(ICON_SIZE, ICON_SIZE)) * 0.5
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(icon)
		var number := _label("", 10, Color("f2e6c8"))
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		number.add_theme_color_override("font_outline_color", Color("12140f"))
		number.add_theme_constant_override("outline_size", 3)
		number.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		number.offset_left = -26
		number.offset_top = -13
		number.offset_right = -3
		number.offset_bottom = -2
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(number)
		grid.add_child(panel)
		slots.append({"panel": panel, "icon": icon, "count": number})

	var act := Button.new()
	act.name = "AllBtn_" + side
	act.text = "全部存入" if side == "bag" else "全部取出"
	act.custom_minimum_size = Vector2(0, 26)
	act.add_theme_stylebox_override("normal", _box(Color("2a251d"), BORDER, 1, 2))
	act.add_theme_color_override("font_color", TEXT)
	act.pressed.connect(_transfer_all.bind(side))
	v.add_child(act)

	_panels[side] = {"grid": grid, "slots": slots, "count_lb": cnt, "cat_btns": cat_btns}
	return col


# ---------------- 刷新与交互 ----------------

func _refresh_side(side: String) -> void:
	var d: Dictionary = _panels.get(side, {})
	var inv: Inventory = inventory if side == "bag" else storage
	if inv == null or d.is_empty():
		return
	var rng := inv.cat_range(_cat)
	var slots: Array = d["slots"]
	for i in slots.size():
		var s: Dictionary = slots[i]
		var gidx := rng.x + i
		var item: Dictionary = inv.slots[gidx] if (gidx < inv.slots.size() and i < inv.cat_cap) else {}
		var qcolor := BORDER
		if item.is_empty():
			s["icon"].texture = null
			s["count"].text = ""
		else:
			var id := String(item["id"])
			var n := int(item["count"])
			s["icon"].texture = ItemDB.icon(id)
			s["count"].text = str(n) if n > 1 else ""
			if QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
				qcolor = QualityDB.color_of(id)
		s["panel"].visible = i < inv.cat_cap
		s["panel"].add_theme_stylebox_override("panel", _box(SLOT_BG, qcolor, 1, 2))
	d["count_lb"].text = "%d / %d 格" % [inv.used_slots(), inv.capacity]
	for e in d["cat_btns"]:
		var b: Button = e["button"]
		var on: bool = e["id"] == _cat
		b.add_theme_color_override("font_color", GOLD if on else DIM)
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
			GOLD if on else BORDER, 1, 2))


func _update_status() -> void:
	if _status_lb == null:
		return
	_status_lb.text = "点行囊物品存入，点仓库物品取出 · 按 F / Esc 关闭"


func _on_slot_gui(ev: InputEvent, side: String, idx: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_on_slot_clicked(side, idx)


## 悬停格子：按当前格内物品显示介绍卡（与行囊 _item_tip_text 同口径）
func _on_slot_hover(side: String, idx: int) -> void:
	if not _open or _tip == null:
		return
	var inv: Inventory = inventory if side == "bag" else storage
	if inv == null or idx >= inv.cat_cap:
		_tip.hide()
		return
	var gidx := inv.cat_range(_cat).x + idx
	if gidx >= inv.slots.size():
		_tip.hide()
		return
	var item: Dictionary = inv.slots[gidx]
	if item.is_empty():
		_tip.hide()
		return
	var id := String(item["id"])
	if HIDDEN_IN_BAG.has(id):
		_tip.hide()
		return
	_tip.show(id)


func _on_slot_hover_exit() -> void:
	if _tip != null:
		_tip.hide()


## 自检 / 截图调试：直接弹某件物品的悬停卡
func debug_show_tip(id: String) -> void:
	if _tip != null:
		_tip.show_text(_tip.text_of(id))


func _on_slot_clicked(side: String, idx: int) -> void:
	if inventory == null or storage == null:
		return
	var inv: Inventory = inventory if side == "bag" else storage
	if idx >= inv.cat_cap:
		return
	var gidx := inv.cat_range(_cat).x + idx
	if gidx >= inv.slots.size():
		return
	var item: Dictionary = inv.slots[gidx]
	if item.is_empty():
		return
	var id := String(item["id"])
	if HIDDEN_IN_BAG.has(id):
		return
	_transfer(inv, storage if side == "bag" else inventory, id)


func _transfer(from_inv: Inventory, to_inv: Inventory, id: String) -> void:
	var n := from_inv.count_of(id)
	if n <= 0:
		return
	var left := to_inv.add(id, n)
	var moved := n - left
	if moved <= 0:
		_toast("放不下「%s」" % ItemDB.display_name(id))
		return
	from_inv.remove(id, moved)
	refresh()
	if left > 0:
		_toast("空间不足，已%s %d / %d 件「%s」" % [
			"存入" if to_inv == storage else "取出", moved, n, ItemDB.display_name(id)])
	else:
		_toast("%s %s ×%d" % ["存入" if to_inv == storage else "取出",
			ItemDB.display_name(id), moved])


func _transfer_all(side: String) -> void:
	if inventory == null or storage == null:
		return
	var from_inv: Inventory = inventory if side == "bag" else storage
	var to_inv: Inventory = storage if side == "bag" else inventory
	var ids: Array = []
	for i in from_inv.cat_range(_cat):
		if i >= from_inv.slots.size():
			break
		var item: Dictionary = from_inv.slots[i]
		if not item.is_empty():
			var id := String(item["id"])
			if not HIDDEN_IN_BAG.has(id) and not ids.has(id):
				ids.append(id)
	var moved_total := 0
	for id in ids:
		var n := from_inv.count_of(id)
		var left := to_inv.add(id, n)
		var moved := n - left
		if moved > 0:
			from_inv.remove(id, moved)
			moved_total += moved
	refresh()
	if moved_total == 0:
		_toast("没有可%s的物品" % ("存入" if side == "bag" else "取出"))
	else:
		_toast("%s %d 件" % ["存入" if side == "bag" else "取出", moved_total])


func _toast(msg: String) -> void:
	if toast_callback.is_valid():
		toast_callback.call(msg)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F:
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
