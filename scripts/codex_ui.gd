extends CanvasLayer
## 图鉴「物品录」（T 键 / 右侧第三块木牌打开）。
##
## 只收「曾经拥有过」的物品：main.discovered 只增不减，卖掉也不撤销。
## 没见过的格子显示问号，名字、描述、价格一律不泄露。
## 风格照 quest_ui / inventory_ui：深木底 + 金边 + 金/灰字，滚轮隐藏但能翻。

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

const PANEL_W := 620.0
const PANEL_H := 358.0
const ALL := "all"

var inventory: Inventory
var discovered: Dictionary = {}      # 直接持有 main 的那份（引用），发现一件这里立刻能读到

var _open := false
var _cat := ALL
var _sel := ""
var _cat_box: VBoxContainer
var _grid: GridContainer
var _status: Label
var _count_lb: Label
var _d_icon_box: Control
var _d_name: Label
var _d_meta: Label
var _d_desc: Label

var _shown: Array = []               # 当前分类下显示的 id（含未发现），供自检读
var _all_ids: Array = []


func _ready() -> void:
	layer = 20                       # 与行囊/任务同层；打开前互相关闭
	visible = false
	_all_ids = ItemMeta.ordered_ids(ItemDB.ITEMS.keys())
	_build_ui()


func is_open() -> bool:
	return _open


func selected_id() -> String:
	return _sel


func shown_ids() -> Array:
	return _shown.duplicate()


func category() -> String:
	return _cat


func open(inv: Inventory, found: Dictionary) -> void:
	inventory = inv
	discovered = found
	_open = true
	visible = true
	_sel = ""
	_cat = ALL
	refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


func refresh() -> void:
	if not _open or _cat_box == null:
		return
	_refresh_categories()
	_refresh_grid()
	_refresh_detail()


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
	body.add_child(_build_categories())
	body.add_child(_build_grid())
	body.add_child(_build_detail())
	col.add_child(_build_bottom())


func _build_header() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 28)
	bar.add_theme_constant_override("separation", 6)
	var title := _label("物品录 · 图鉴", 14, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(title)
	_count_lb = _label("", 10, DIM)
	_count_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_count_lb)
	return bar


func _build_categories() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(122, 0)
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 5)
	m.add_theme_constant_override("margin_top", 5)
	m.add_theme_constant_override("margin_right", 5)
	m.add_theme_constant_override("margin_bottom", 5)
	card.add_child(m)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	m.add_child(scroll)
	_cat_box = VBoxContainer.new()
	_cat_box.name = "CodexCategories"
	_cat_box.add_theme_constant_override("separation", 4)
	_cat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_cat_box)
	return card


func _build_grid() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(230, 0)
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var scroll := ScrollContainer.new()
	scroll.name = "CodexScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	m.add_child(scroll)
	_grid = GridContainer.new()
	_grid.name = "CodexGrid"
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	return card


func _build_detail() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(210, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 9)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 9)
	m.add_theme_constant_override("margin_bottom", 8)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	m.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	v.add_child(top)
	_d_icon_box = Control.new()
	_d_icon_box.custom_minimum_size = Vector2(32, 32)
	top.add_child(_d_icon_box)
	var namebox := VBoxContainer.new()
	namebox.add_theme_constant_override("separation", 1)
	namebox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(namebox)
	_d_name = _label("", 13, TEXT)
	namebox.add_child(_d_name)
	_d_meta = _label("", 9, DIM)
	namebox.add_child(_d_meta)

	var line := ColorRect.new()
	line.color = BORDER
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	_d_desc = _label("", 11, DIM)
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_d_desc)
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
func _refresh_categories() -> void:
	for c in _cat_box.get_children():
		_cat_box.remove_child(c)
		c.queue_free()

	var cats: Array = [{"id": ALL, "label": "全部"}]
	cats.append_array(ItemMeta.CATEGORIES)
	for c in cats:
		var cd: Dictionary = c
		var cid := String(cd.get("id", ""))
		var ids := _ids_in(cid)
		var got := 0
		for id in ids:
			if discovered.has(String(id)):
				got += 1
		_cat_box.add_child(_build_cat_row(cid, String(cd.get("label", cid)), got, ids.size()))


func _ids_in(cat: String) -> Array:
	var out: Array = []
	for id in _all_ids:
		if cat == ALL or ItemMeta.category_of(String(id)) == cat:
			out.append(String(id))
	return out


func _build_cat_row(cid: String, label: String, got: int, total: int) -> Control:
	var on := cid == _cat
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 30)
	row.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
		SEL_BORDER if on else BORDER, 1, 2))
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.gui_input.connect(_on_cat_input.bind(cid))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_top", 2)
	m.add_theme_constant_override("margin_right", 4)
	m.add_theme_constant_override("margin_bottom", 2)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	v.add_child(_label(label, 11, GOLD if on else TEXT))
	v.add_child(_label("%d / %d" % [got, total], 9, DIM))
	return row


func _refresh_grid() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_shown = _ids_in(_cat)

	# 当前选中的不在这一类里就退回第一条（已发现的优先，别一进来就盯着问号）
	if _shown.size() > 0 and not _shown.has(_sel):
		_sel = ""
		if discovered.has(String(_shown[0])):
			_sel = String(_shown[0])
		else:
			for id in _shown:
				if discovered.has(String(id)):
					_sel = String(id)
					break
			if _sel == "":
				_sel = String(_shown[0])

	for id in _shown:
		_grid.add_child(_build_cell(String(id)))

	var got := 0
	for id in _all_ids:
		if discovered.has(String(id)):
			got += 1
	_count_lb.text = "已收录 %d / %d" % [got, _all_ids.size()]
	_status.text = "T / Esc 关闭　·　左键点条目看详情　·　未收录的留白待寻"
	_refresh_detail()


func _cell_border(id: String, on: bool) -> Color:
	# 未发现的格子不泄露品质，一律灰边；已发现的按品质色（凡品/武学保留默认边）
	if not discovered.has(id):
		return SEL_BORDER if on else BORDER
	if QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
		return QualityDB.color_of(id)
	return SEL_BORDER if on else BORDER


func _build_cell(id: String) -> Control:
	var found := discovered.has(id)
	var on := id == _sel
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(40, 40)
	cell.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
		_cell_border(id, on), 1, 2))
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.gui_input.connect(_on_cell_input.bind(id))
	cell.name = "Cell_" + id

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(center)

	if found:
		var tex := ItemDB.icon(id)
		if tex != null:
			var icon := TextureRect.new()
			icon.texture = tex
			icon.custom_minimum_size = Vector2(28, 28)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			center.add_child(icon)
	else:
		var q := _label("?", 17, Color("5a5347"))
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		center.add_child(q)
	return cell


func _refresh_detail() -> void:
	for c in _d_icon_box.get_children():
		_d_icon_box.remove_child(c)
		c.queue_free()

	if _sel == "":
		_d_name.text = "物品录"
		_d_name.add_theme_color_override("font_color", GOLD)
		_d_meta.text = ""
		_d_desc.text = "左键点一格，看看收了什么。"
		return

	if not discovered.has(_sel):
		_d_name.text = "？？？"
		_d_name.add_theme_color_override("font_color", DIM)
		_d_meta.text = ItemMeta.label_of(ItemMeta.category_of(_sel)) + " · 尚未收录"
		_d_desc.text = "还没见过这东西。\n在镇上走走，或买一件、捡一件，就能记进册子。"
		return

	var tex := ItemDB.icon(_sel)
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_icon_box.add_child(icon)

	_d_name.text = ItemDB.display_name(_sel)
	_d_name.add_theme_color_override("font_color", QualityDB.color_of(_sel))
	var cat := ItemMeta.label_of(ItemMeta.category_of(_sel))
	var held := 0 if inventory == null else inventory.count_of(_sel)
	var price := ItemDB.buy_price(_sel)
	var sell := ItemDB.sell_price(_sel)
	var meta := ""
	var qfull := QualityDB.full_label(_sel)
	if qfull != "":
		meta += "[%s] " % qfull
	meta += "%s　·　持有 %d" % [cat, held]
	if price > 0:
		meta += "　·　买 %d 文" % price
	elif sell > 0:
		meta += "　·　卖 %d 文" % sell
	_d_meta.text = meta
	_d_desc.text = ItemDB.description(_sel)


# ---------------- 交互 ----------------
func _on_cat_input(event: InputEvent, cid: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	_cat = cid
	_sel = ""
	_refresh_categories()
	_refresh_grid()


func _on_cell_input(event: InputEvent, id: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	_sel = id
	# 只换边框，不整块重建 —— 重建会把刚点下的格子换掉，也会让滚轮跳回顶部
	for i in _shown.size():
		var e := String(_shown[i])
		var cell: Control = _grid.get_child(i)
		if cell == null:
			continue
		var on := e == _sel
		cell.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
			_cell_border(e, on), 1, 2))
	_refresh_detail()
