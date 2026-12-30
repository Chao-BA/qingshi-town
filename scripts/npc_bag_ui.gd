extends CanvasLayer
## NPC 私物背包查看面板（2026-12-21）：只读，点头像 → 右侧交互菜单 → 背包打开。
## 显示该 NPC 的随身私物（6 分类格子，按真实容量画满），是叠在角色页上的浮层——
## 不居中全屏、不盖住整个游戏。私物有限、归 NPC 自己所有；与商店无限供货分离。
## 后续 C 阶段以物换物、D 阶段偷窃都复用这份 npc_bags 数据，本面板只读不改动它。
## 风格沿用 storage_ui / inventory_ui：深木底 + 金边 + 38px 格 / 32px 整数倍图标。

signal closed

const MARTIAL_SCRIPT := preload("res://scripts/martial.gd")
const ITEM_STATS := preload("res://scripts/item_stats.gd")

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color(0.078, 0.075, 0.059, 0.62)
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

const SLOT_SIZE := 38.0
const ICON_SIZE := 32.0
const SLOT_OUTER := SLOT_SIZE + 2.0
const GRID_COLS := 6
const HIDDEN_IN_BAG := ["copper_coin", "spirit_stone"]
## 面板最多画到 30 格（乐绾宁劣质储物袋 +12 = 30），5 行 × 6 列。
const MAX_GRID_SLOTS := 30

## 浮层尺寸：叠在角色页模块上，缩到 6 列 × 5 行格子能放下、不盖住整屏。
## 逻辑视口 640×400，面板靠右中立在角色页模块区，四周留游戏场景可见。
const PANEL_W := 330.0
const PANEL_H := 322.0

var _open := false
var _npc_id := ""
var _display_name := ""
var _bag: Inventory = null
var _cat := "equip"
var _root: Control
var _title_lb: Label
var _status_lb: Label
var _slots: Array = []
var _cat_btns: Array = []
# 物品悬浮介绍卡（和行囊同画风，跟随鼠标、自动避让视口边界）
var _tip_panel: Panel
var _tip_label: Label
var _tip_token := 0
var _martial_probe = null   # 懒加载：秘籍详情行用（只读，不进存档）


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


## npc_id：NPC 表 id；display：显示名；bag：该 NPC 的私物 Inventory。
## equipment 参数保留只为兼容 main 旧调用，面板已不显示穿着，忽略即可。
func open(npc_id: String, display: String, bag: Inventory, equipment = null) -> void:
	_npc_id = npc_id
	_display_name = display
	_bag = bag
	_cat = "equip"
	_open = true
	visible = true
	refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_hide_tip()
	closed.emit()


func refresh() -> void:
	if not _open or _root == null:
		return
	if _title_lb != null:
		_title_lb.text = "%s 的行囊" % _display_name
	_refresh_grid()
	_hide_tip()   # 切分类/重建格子时先收掉介绍卡，避免停在旧物品上
	if _status_lb != null:
		var cap := _bag.cat_cap if _bag != null else 0
		var used := _bag.used_slots() if _bag != null else 0
		_status_lb.text = "私物 %d 件 · 容量 %d · 按 F / Esc 关闭" % [used, cap]


func set_category(cat: String) -> void:
	if not ItemMeta.CATEGORIES.any(func(c): return String(c["id"]) == cat):
		return
	_cat = cat
	refresh()


## 自检用：当前分类下可见的私物 id
func shown_ids() -> Array:
	var out: Array = []
	if _bag == null:
		return out
	var rng := _bag.cat_range(_cat)
	for i in _slots.size():
		var gidx := rng.x + i
		if gidx >= _bag.slots.size():
			break
		var item: Dictionary = _bag.slots[gidx]
		if not item.is_empty() and not HIDDEN_IN_BAG.has(String(item["id"])):
			out.append(String(item["id"]))
	return out


# ---------------- 构建 ----------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 浮层叠在角色页模块上：root 不吞鼠标，面板外的点击穿透给角色页，整个游戏不被盖住。
	# 关闭只靠面板内「关闭」按钮 + F / Esc。
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var box := PanelContainer.new()
	box.name = "NpcBagPanel"
	box.set_anchors_preset(Control.PRESET_CENTER)
	# 逻辑视口 640×400：角色页模块区大致 x∈[150,620]。浮层靠右中立，四周露出游戏场景。
	box.offset_left = -100.0
	box.offset_right = -100.0 + PANEL_W
	box.offset_top = -PANEL_H * 0.5 + 6.0
	box.offset_bottom = PANEL_H * 0.5 + 6.0
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	_root.add_child(box)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_bottom", 10)
	box.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	m.add_child(v)

	var head := HBoxContainer.new()
	_title_lb = _label("", 15, GOLD)
	_title_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title_lb)
	var close_btn := Button.new()
	close_btn.name = "NpcBagClose"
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

	var cat_box := HBoxContainer.new()
	cat_box.add_theme_constant_override("separation", 3)
	for c in ItemMeta.CATEGORIES:
		var b := Button.new()
		b.text = String(c["label"])
		b.custom_minimum_size = Vector2(42, 24)
		b.add_theme_font_size_override("font_size", 10)
		b.pressed.connect(set_category.bind(String(c["id"])))
		cat_box.add_child(b)
		_cat_btns.append({"id": String(c["id"]), "button": b})
	v.add_child(cat_box)

	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = GRID_COLS
	grid.custom_minimum_size = Vector2(GRID_COLS * SLOT_OUTER, (MAX_GRID_SLOTS / GRID_COLS) * SLOT_OUTER)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for i in MAX_GRID_SLOTS:
		var panel := PanelContainer.new()
		panel.name = "Slot_%d" % i
		panel.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		panel.add_theme_stylebox_override("panel", _box(SLOT_BG, BORDER, 1, 2))
		panel.mouse_filter = Control.MOUSE_FILTER_STOP   # 收鼠标以触发悬浮介绍卡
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
		panel.mouse_entered.connect(_on_slot_hover.bind(i))
		panel.mouse_exited.connect(_hide_tip)
		grid.add_child(panel)
		_slots.append({"panel": panel, "icon": icon, "count": number, "item_id": ""})

	_status_lb = _label("", 10, DIM)
	_status_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status_lb)

	_build_tip()


# ---------------- 刷新 ----------------

func _refresh_grid() -> void:
	if _bag == null:
		for s in _slots:
			s["icon"].texture = null
			s["count"].text = ""
			s["panel"].visible = false
		return
	var rng := _bag.cat_range(_cat)
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		var gidx := rng.x + i
		var item: Dictionary = _bag.slots[gidx] if (gidx < _bag.slots.size() and i < _bag.cat_cap) else {}
		var qcolor := BORDER
		s["item_id"] = ""
		if item.is_empty():
			s["icon"].texture = null
			s["count"].text = ""
		else:
			var id := String(item["id"])
			var n := int(item["count"])
			s["item_id"] = id
			s["icon"].texture = ItemDB.icon(id)
			s["count"].text = str(n) if n > 1 else ""
			if QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
				qcolor = QualityDB.color_of(id)
		s["panel"].visible = i < _bag.cat_cap
		s["panel"].add_theme_stylebox_override("panel", _box(SLOT_BG, qcolor, 1, 2))
	for e in _cat_btns:
		var b: Button = e["button"]
		var on: bool = e["id"] == _cat
		b.add_theme_color_override("font_color", GOLD if on else DIM)
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
			GOLD if on else BORDER, 1, 2))


# ---------------- 物品悬浮介绍卡（和行囊同画风） ----------------
func _build_tip() -> void:
	_tip_panel = Panel.new()
	_tip_panel.name = "NpcItemTip"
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


const SEL_BORDER := Color("d8bb78")

func _on_slot_hover(idx: int) -> void:
	if idx >= _slots.size():
		return
	var id := String(_slots[idx].get("item_id", ""))
	if id.is_empty():
		_hide_tip()
		return
	var text := _item_tip_text(id)
	_tip_label.text = text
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
	_tip_token += 1
	if _tip_panel != null:
		_tip_panel.visible = false


## 物品悬停文案：与 inventory_ui._item_tip_text 同源口径（全局单例查表），本面板只读不穿戴，
## 所以不显示"→ 某槽位"那句去向，其余（品质/分类/数值/介绍）一致。
func _item_tip_text(id: String) -> String:
	var head := ItemDB.display_name(id)
	var qfull := QualityDB.full_label(id)
	if qfull != "":
		head += " · " + qfull
	var meta := ItemMeta.full_label_of(id)
	var lines: Array = [head, meta]
	var rows: Array = ITEM_STATS.display_rows(id)
	if MARTIAL_SCRIPT.has_martial(id):
		if _martial_probe == null:
			_martial_probe = MARTIAL_SCRIPT.new()
		rows = _martial_probe.detail_rows(id)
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
